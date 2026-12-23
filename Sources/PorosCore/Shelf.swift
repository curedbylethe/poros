import Combine
import Foundation

package struct ClipItem: Identifiable, Equatable {
    package let id: UUID
    package let name: String
    package let url: URL
    package let size: UInt64
    package let method: StageMethod
    fileprivate let meta: VerifiedObjectMeta
    package var activeDrags: Int = 0
    package var lastDragEndedAt: Date?

    package static func == (lhs: ClipItem, rhs: ClipItem) -> Bool { lhs.id == rhs.id }

    package var listedItem: ListedItem {
        ListedItem(id: id, name: name, size: size, method: method)
    }
}

private struct RetiredItem {
    let id: UUID
    let name: String
    let size: UInt64
    let retiredAt: Date
    var activeDrags: Int
    var lastDragEndedAt: Date?
}

package struct ValidatedCandidate {
    package let ref: StagedRef
    package let meta: VerifiedObjectMeta
}

package struct ValidatedBatch {
    package let batchId: UUID
    package let candidates: [ValidatedCandidate]

    package init(batchId: UUID, candidates: [ValidatedCandidate]) {
        self.batchId = batchId
        self.candidates = candidates
    }
}

package enum Change {
    case list, clear, add(ValidatedBatch), remove(UUID), status, show, hide

    package init(_ request: Request, layout: SpoolLayout) throws {
        try request.validate()
        switch request.op {
        case .put: throw Failure.usage
        case .remove: self = .remove(request.id!)
        case .status: self = .status
        case .show: self = .show
        case .hide: self = .hide
        case .list: self = .list
        case .clear: self = .clear
        case .add:
            guard let batchId = request.batchId, let objects = request.objects else {
                throw Failure.rejected
            }
            let candidates = try Shelf.validateBatchOffMain(batchId: batchId, refs: objects, layout: layout)
            self = .add(ValidatedBatch(batchId: batchId, candidates: candidates))
        }
    }
}

package final class Shelf: ObservableObject {
    @Published package private(set) var items: [ClipItem] = []
    private var retired: [UUID: RetiredItem] = [:]

    package let layout: SpoolLayout
    package let policy: SpoolPolicy
    package var onVisibility: ((Bool) -> Void)?
    package var onNewItems: (() -> Void)?

    package init(layout: SpoolLayout, policy: SpoolPolicy = .defaultPolicy) {
        self.layout = layout
        self.policy = policy
    }

    package var activeBytes: UInt64 {
        items.reduce(0) { $0 + $1.size }
    }

    package var retiredBytes: UInt64 {
        retired.values.reduce(0) { $0 + $1.size }
    }

    package var retiredCount: Int {
        retired.count
    }

    package static func validateBatchOffMain(
        batchId: UUID,
        refs: [StagedRef],
        layout: SpoolLayout
    ) throws -> [ValidatedCandidate] {
        let stagingFD: Int32
        let stagingDev: dev_t
        do {
            (stagingFD, stagingDev) = try openVerifiedDir(path: layout.stagingDir)
        } catch {
            throw Failure.rejected
        }
        defer { close(stagingFD) }

        let batchFD = try openVerifiedSubdir(parentFD: stagingFD, name: batchId.uuidString, expectedDev: stagingDev)
        defer { close(batchFD) }

        var seenIds = Set<UUID>()
        var results: [ValidatedCandidate] = []
        for (index, ref) in refs.enumerated() {
            guard seenIds.insert(ref.objectId).inserted else {
                throw PathFailure(failure: .rejected, index: index)
            }
            do {
                let objFD = try openVerifiedSubdir(
                    parentFD: batchFD,
                    name: ref.objectId.uuidString,
                    expectedDev: stagingDev
                )
                defer { close(objFD) }
                let meta = try verifyStagedObject(
                    dirFD: objFD,
                    filename: ref.filename,
                    expectedSize: ref.size,
                    expectedDev: stagingDev
                )
                results.append(ValidatedCandidate(ref: ref, meta: meta))
            } catch let failure as Failure {
                throw PathFailure(failure: failure, index: index)
            }
        }
        return results
    }

    package func startupRecovery(now: Date = Date()) {
        try? layout.ensureSpoolDirs()
        sweepStagingOrphans(now: now, ignoreLocklessGrace: false)

        guard let (objectsFD, objectsDev) = try? openVerifiedDir(path: layout.objectsDir) else { return }
        defer { close(objectsFD) }
        let scanFD = dup(objectsFD)
        guard scanFD >= 0, let dir = fdopendir(scanFD) else {
            if scanFD >= 0 { close(scanFD) }
            return
        }
        defer { closedir(dir) }

        while let entry = readdir(dir) {
            let name = entryName(entry)
            if name == "." || name == ".." { continue }
            removeChildDirSafely(parentFD: objectsFD, name: name, expectedDev: objectsDev, maxDepth: 1)
        }
    }

    package func sweepStagingOrphans(now: Date = Date(), ignoreLocklessGrace: Bool = false) {
        guard let (stagingFD, stagingDev) = try? openVerifiedDir(path: layout.stagingDir) else { return }
        defer { close(stagingFD) }
        guard flock(stagingFD, LOCK_EX | LOCK_NB) == 0 else { return }
        let scanFD = dup(stagingFD)
        guard scanFD >= 0, let dir = fdopendir(scanFD) else {
            if scanFD >= 0 { close(scanFD) }
            return
        }
        defer { closedir(dir) }

        while let entry = readdir(dir) {
            let name = entryName(entry)
            if name == "." || name == ".." { continue }
            let subFD = openat(stagingFD, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard subFD >= 0 else {
                removeChildDirSafely(parentFD: stagingFD, name: name, expectedDev: stagingDev, maxDepth: 0)
                continue
            }
            var dirInfo = stat()
            guard fstat(subFD, &dirInfo) == 0,
                  (dirInfo.st_mode & S_IFMT) == S_IFDIR,
                  dirInfo.st_uid == geteuid(),
                  dirInfo.st_dev == stagingDev else {
                close(subFD)
                continue
            }

            let lockFD = openat(subFD, ".lock", O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
            if lockFD >= 0 {
                let locked = flock(lockFD, LOCK_EX | LOCK_NB) == 0
                close(lockFD)
                close(subFD)
                if locked {
                    removeChildDirSafely(parentFD: stagingFD, name: name, expectedDev: stagingDev, maxDepth: 32)
                }
            } else {
                close(subFD)
                let mtime = Date(
                    timeIntervalSince1970: TimeInterval(dirInfo.st_mtimespec.tv_sec)
                        + TimeInterval(dirInfo.st_mtimespec.tv_nsec) / 1_000_000_000
                )
                if ignoreLocklessGrace || now.timeIntervalSince(mtime) >= policy.stagingLocklessGrace {
                    removeChildDirSafely(parentFD: stagingFD, name: name, expectedDev: stagingDev, maxDepth: 32)
                }
            }
        }
    }

    package func sweepRetired(now: Date = Date()) {
        guard !retired.isEmpty else { return }
        guard let (objectsFD, objectsDev) = try? openVerifiedDir(path: layout.objectsDir) else { return }
        defer { close(objectsFD) }

        for id in Array(retired.keys) {
            guard let entry = retired[id], entry.activeDrags == 0 else { continue }
            let anchor = max(entry.retiredAt, entry.lastDragEndedAt ?? .distantPast)
            if now.timeIntervalSince(anchor) >= policy.retentionGrace {
                removeChildDirSafely(
                    parentFD: objectsFD,
                    name: id.uuidString,
                    expectedDev: objectsDev,
                    maxDepth: 1
                )
                retired.removeValue(forKey: id)
            }
        }
    }

    package func shutdownCleanup() {
        items = []
        retired.removeAll()
        if let (objectsFD, objectsDev) = try? openVerifiedDir(path: layout.objectsDir) {
            defer { close(objectsFD) }
            let scanFD = dup(objectsFD)
            if scanFD >= 0, let dir = fdopendir(scanFD) {
                while let entry = readdir(dir) {
                    let name = entryName(entry)
                    if name == "." || name == ".." { continue }
                    removeChildDirSafely(parentFD: objectsFD, name: name, expectedDev: objectsDev, maxDepth: 1)
                }
                closedir(dir)
            } else if scanFD >= 0 {
                close(scanFD)
            }
        }
        sweepStagingOrphans()
    }

    private func retireItem(_ item: ClipItem, at date: Date) {
        retired[item.id] = RetiredItem(
            id: item.id,
            name: item.name,
            size: item.size,
            retiredAt: date,
            activeDrags: item.activeDrags,
            lastDragEndedAt: item.lastDragEndedAt
        )
    }

    package func clear(now: Date = Date()) {
        for item in items {
            retireItem(item, at: now)
        }
        items = []
    }

    package func remove(_ item: ClipItem, now: Date = Date()) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        let removed = items.remove(at: index)
        retireItem(removed, at: now)
    }

    package func beginDrag(ids: [UUID]) {
        for id in ids {
            if let idx = items.firstIndex(where: { $0.id == id }) {
                items[idx].activeDrags += 1
            } else if var retiredEntry = retired[id] {
                retiredEntry.activeDrags += 1
                retired[id] = retiredEntry
            }
        }
    }

    package func endDrag(ids: [UUID], now: Date = Date()) {
        for id in ids {
            if let idx = items.firstIndex(where: { $0.id == id }) {
                items[idx].activeDrags = max(0, items[idx].activeDrags - 1)
                items[idx].lastDragEndedAt = now
            } else if var retiredEntry = retired[id] {
                retiredEntry.activeDrags = max(0, retiredEntry.activeDrags - 1)
                retiredEntry.lastDragEndedAt = now
                retired[id] = retiredEntry
            }
        }
    }

    package func canOffer(_ candidates: [ClipItem]) -> ClipItem? {
        guard !candidates.isEmpty else { return nil }
        guard let (objectsFD, objectsDev) = try? openVerifiedDir(path: layout.objectsDir) else {
            return candidates.first
        }
        defer { close(objectsFD) }

        for candidate in candidates {
            guard let objFD = try? openVerifiedSubdir(
                parentFD: objectsFD,
                name: candidate.id.uuidString,
                expectedDev: objectsDev
            ) else {
                return candidate
            }
            defer { close(objFD) }
            guard let meta = try? verifyStagedObject(
                dirFD: objFD,
                filename: candidate.name,
                expectedSize: candidate.size,
                expectedDev: objectsDev
            ), meta == candidate.meta else {
                return candidate
            }
        }
        return nil
    }

    // The caller serializes selection and opening with shelf mutations and GC.
    package func openForPut(_ selection: PutSelection) throws -> [(item: ListedItem, fd: Int32)] {
        let selected = try selection.resolve(in: items)
        let (objectsFD, dev) = try openVerifiedDir(path: layout.objectsDir)
        defer { close(objectsFD) }

        var opened: [(ListedItem, Int32)] = []
        do {
            for item in selected {
                let dir = try openVerifiedSubdir(parentFD: objectsFD, name: item.id.uuidString, expectedDev: dev)
                defer { close(dir) }
                let (fd, meta) = try openStagedObject(
                    dirFD: dir, filename: item.name, expectedSize: item.size, expectedDev: dev
                )
                guard meta == item.meta else {
                    close(fd)
                    throw Failure.rejected
                }
                opened.append((item.listedItem, fd))
            }
            return opened
        } catch {
            for (_, fd) in opened { close(fd) }
            throw error
        }
    }

    package func commit(_ change: Change, now: Date = Date()) throws -> Reply {
        switch change {
        case .status:
            return Reply(count: items.count)
        case .show:
            onVisibility?(true)
            return Reply(count: items.count)
        case .hide:
            onVisibility?(false)
            return Reply(count: items.count)
        case .remove(let id):
            guard let index = items.firstIndex(where: { $0.id == id }) else {
                return Reply(error: .missing)
            }
            let removed = items.remove(at: index)
            retireItem(removed, at: now)
            return Reply(count: items.count)
        case .list:
            return Reply(items: items.map(\.listedItem), count: items.count)
        case .clear:
            clear(now: now)
            return Reply(count: 0)
        case .add(let batch):
            return try commitAdd(batch, now: now)
        }
    }

    private func commitAdd(_ batch: ValidatedBatch, now: Date) throws -> Reply {
        sweepRetired(now: now)
        sweepStagingOrphans(now: now)

        var batchBytes: UInt64 = 0
        for (index, candidate) in batch.candidates.enumerated() {
            if items.contains(where: { $0.id == candidate.ref.objectId })
                || retired[candidate.ref.objectId] != nil {
                throw PathFailure(failure: .rejected, index: index)
            }
            let (next, overflow) = batchBytes.addingReportingOverflow(candidate.meta.size)
            guard !overflow else { throw Failure.rejected }
            batchBytes = next
        }

        let currentUsed = activeBytes + retiredBytes
        let (projected, overflow) = currentUsed.addingReportingOverflow(batchBytes)
        guard !overflow, projected <= policy.maxTotalBytes else {
            throw Failure.rejected
        }

        try layout.ensureSpoolDirs()
        let (stagingFD, stagingDev) = try openVerifiedDir(path: layout.stagingDir)
        defer { close(stagingFD) }
        let (objectsFD, objectsDev) = try openVerifiedDir(path: layout.objectsDir, expectedDev: stagingDev)
        defer { close(objectsFD) }
        let batchFD = try openVerifiedSubdir(parentFD: stagingFD, name: batch.batchId.uuidString, expectedDev: stagingDev)
        defer { close(batchFD) }

        var movedIds: [UUID] = []
        func rollbackMoves() {
            for prev in movedIds.reversed() {
                let prevName = prev.uuidString
                _ = prevName.withCString { renameat(objectsFD, $0, batchFD, $0) }
            }
        }

        for candidate in batch.candidates {
            let name = candidate.ref.objectId.uuidString
            let rc = name.withCString { renameat(batchFD, $0, objectsFD, $0) }
            guard rc == 0 else {
                rollbackMoves()
                throw Failure.unavailable
            }
            movedIds.append(candidate.ref.objectId)
        }

        var admitted: [ClipItem] = []
        for (index, candidate) in batch.candidates.enumerated() {
            do {
                let objFD = try openVerifiedSubdir(
                    parentFD: objectsFD,
                    name: candidate.ref.objectId.uuidString,
                    expectedDev: objectsDev
                )
                defer { close(objFD) }
                let verified = try verifyStagedObject(
                    dirFD: objFD,
                    filename: candidate.ref.filename,
                    expectedSize: candidate.meta.size,
                    expectedDev: objectsDev
                )
                guard verified == candidate.meta else {
                    rollbackMoves()
                    throw PathFailure(failure: .rejected, index: index)
                }
                let objectPath = layout.objectsDir
                    + "/" + candidate.ref.objectId.uuidString
                    + "/" + candidate.ref.filename
                admitted.append(ClipItem(
                    id: candidate.ref.objectId,
                    name: candidate.ref.filename,
                    url: URL(fileURLWithPath: objectPath, isDirectory: false),
                    size: verified.size,
                    method: candidate.ref.method,
                    meta: verified
                ))
            } catch let error as PathFailure {
                rollbackMoves()
                throw error
            } catch let failure as Failure {
                rollbackMoves()
                throw PathFailure(failure: failure, index: index)
            }
        }

        removeChildDirSafely(
            parentFD: stagingFD,
            name: batch.batchId.uuidString,
            expectedDev: stagingDev,
            maxDepth: 2
        )

        var combined = admitted + items
        if combined.count > policy.maxShelfEntries {
            for evicted in combined.dropFirst(policy.maxShelfEntries) {
                retireItem(evicted, at: now)
            }
            combined = Array(combined.prefix(policy.maxShelfEntries))
        }
        items = combined
        onNewItems?()
        return Reply(count: items.count)
    }
}
