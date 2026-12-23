import Darwin
import XCTest
@testable import PorosCore

final class SpoolTests: XCTestCase {
    let root = "/private/tmp/poros-spool-tests-\(UUID().uuidString)"
    let files = FileManager.default
    var layout: SpoolLayout!

    override func setUpWithError() throws {
        try files.createDirectory(atPath: root, withIntermediateDirectories: false)
        layout = try SpoolLayout(directory: root + "/run")
    }

    override func tearDownWithError() throws {
        // Clear any user-immutable flags created by tests before removing directory.
        let enumerator = files.enumerator(atPath: root)
        while let rel = enumerator?.nextObject() as? String {
            _ = chflags(root + "/" + rel, 0)
        }
        try files.removeItem(atPath: root)
    }

    private func stageAndCommit(
        _ rawPaths: [String],
        shelf: Shelf,
        policy: SpoolPolicy = .defaultPolicy,
        forceCopy: Bool = false
    ) throws -> Reply {
        let sources = try SpoolStager.openAndValidateSources(rawPaths, cwd: root, policy: policy)
        let batch = try SpoolStager.stageBatch(
            sources: sources,
            layout: shelf.layout,
            policy: policy,
            forceCopy: forceCopy
        )
        defer { batch.cleanup() }
        let request = try Request(op: .add, batchId: batch.batchId, objects: batch.refs)
        let change = try Change(request, layout: shelf.layout)
        return try shelf.commit(change)
    }

    func testDescriptorValidationAndFIFONonBlock() throws {
        let dir = root + "/subdir"
        try files.createDirectory(atPath: dir, withIntermediateDirectories: false)
        let fifo = root + "/pipe"
        XCTAssertEqual(mkfifo(fifo, 0o600), 0)
        let target = root + "/target.txt"
        try "payload".write(toFile: target, atomically: true, encoding: .utf8)
        let link = root + "/sym.txt"
        try files.createSymbolicLink(atPath: link, withDestinationPath: target)
        let dangling = root + "/dangling.txt"
        try files.createSymbolicLink(atPath: dangling, withDestinationPath: root + "/nonexistent")

        XCTAssertThrowsError(try SpoolStager.openAndValidateSources([dir], cwd: root)) {
            XCTAssertEqual(($0 as? PathFailure)?.failure, .rejected)
        }
        let start = Date()
        XCTAssertThrowsError(try SpoolStager.openAndValidateSources([fifo], cwd: root)) {
            XCTAssertEqual(($0 as? PathFailure)?.failure, .rejected)
        }
        XCTAssertLessThan(Date().timeIntervalSince(start), 1.0)
        XCTAssertThrowsError(try SpoolStager.openAndValidateSources([dangling], cwd: root)) {
            XCTAssertEqual(($0 as? PathFailure)?.failure, .missing)
        }

        // Batch dedup by (dev, ino) keeps first occurrence (link name).
        let sources = try SpoolStager.openAndValidateSources([link, target], cwd: root)
        XCTAssertEqual(sources.count, 1)
        XCTAssertEqual(sources[0].filename, "sym.txt")
        for s in sources { close(s.fd) }
    }

    func testCloneAndCopyMetadataHardeningAndQuarantine() throws {
        let src = root + "/src.bin"
        let payload = Data("quarantine-and-acl-test\n".utf8)
        try payload.write(to: URL(fileURLWithPath: src))
        XCTAssertEqual(chmod(src, 0o755), 0)

        let qVal = Array("0081;65000000;Safari;".utf8)
        let cVal = Array("custom".utf8)
        let rVal = Array("resource-fork-bytes".utf8)
        XCTAssertEqual(setxattr(src, SpoolPolicy.quarantineXattr, qVal, qVal.count, 0, 0), 0)
        XCTAssertEqual(setxattr(src, "com.poros.custom", cVal, cVal.count, 0, 0), 0)
        XCTAssertEqual(setxattr(src, SpoolPolicy.resourceForkXattr, rVal, rVal.count, 0, 0), 0)

        // Attach an ACL via /bin/chmod if supported.
        let aclProc = Process()
        aclProc.executableURL = URL(fileURLWithPath: "/bin/chmod")
        aclProc.arguments = ["+a", "everyone allow read", src]
        try aclProc.run()
        aclProc.waitUntilExit()
        XCTAssertEqual(aclProc.terminationStatus, 0)
        XCTAssertEqual(chflags(src, UInt32(UF_IMMUTABLE)), 0)
        defer { _ = chflags(src, 0) }

        let shelf = Shelf(layout: layout)
        for forceCopy in [false, true] {
            _ = try stageAndCommit([src], shelf: shelf, forceCopy: forceCopy)
            let item = try XCTUnwrap(shelf.items.first)
            XCTAssertEqual(item.method, forceCopy ? .copy : .clone)
            XCTAssertEqual(try Data(contentsOf: item.url), payload)

            var st = stat()
            XCTAssertEqual(lstat(item.url.path, &st), 0)
            XCTAssertEqual(st.st_mode & 0o777, 0o400)
            XCTAssertEqual(st.st_nlink, 1)
            XCTAssertEqual(st.st_flags & UInt32(UF_IMMUTABLE | UF_APPEND), 0)

            // Quarantine preserved; custom & resource-fork xattrs stripped.
            XCTAssertGreaterThan(getxattr(item.url.path, SpoolPolicy.quarantineXattr, nil, 0, 0, 0), 0)
            XCTAssertEqual(getxattr(item.url.path, "com.poros.custom", nil, 0, 0, 0), -1)
            XCTAssertEqual(getxattr(item.url.path, SpoolPolicy.resourceForkXattr, nil, 0, 0, 0), -1)

            // ACL stripped.
            let acl = acl_get_file(item.url.path, ACL_TYPE_EXTENDED)
            if let acl {
                var entry: acl_entry_t?
                XCTAssertNotEqual(acl_get_entry(acl, ACL_FIRST_ENTRY.rawValue, &entry), 0)
                acl_free(UnsafeMutableRawPointer(acl))
            }
        }
    }

    func testCopyByteCapEnforcement() throws {
        let src = root + "/big.bin"
        try Data(repeating: 0x41, count: 2048).write(to: URL(fileURLWithPath: src))
        let policy = SpoolPolicy(maxCopyBytes: 1024)
        let sources = try SpoolStager.openAndValidateSources([src], cwd: root, policy: policy)
        XCTAssertThrowsError(
            try SpoolStager.stageBatch(sources: sources, layout: layout, policy: policy, forceCopy: true)
        ) {
            XCTAssertEqual(($0 as? PathFailure)?.failure, .rejected)
        }
        let leftoverStaging = (try? files.contentsOfDirectory(atPath: layout.stagingDir)) ?? []
        XCTAssertTrue(leftoverStaging.isEmpty)
    }

    func testCopyIgnoresSourceOffset() throws {
        // Reopening /dev/fd/N shares the caller's file offset.
        let src = root + "/offset.txt"
        try Data("hello world\n".utf8).write(to: URL(fileURLWithPath: src))
        let sources = try SpoolStager.openAndValidateSources([src], cwd: root)
        XCTAssertEqual(lseek(sources[0].fd, 6, SEEK_SET), 6)
        let batch = try SpoolStager.stageBatch(sources: sources, layout: layout, forceCopy: true)
        defer { batch.cleanup() }
        XCTAssertEqual(batch.refs[0].size, 12)
    }

    func testStreamStagingBoundsAndHardening() throws {
        let limit = 300 * 1024
        let policy = SpoolPolicy(maxCopyBytes: UInt64(limit))
        func stage(_ data: Data) throws -> SpoolStager.PreparedBatch {
            let pipe = Pipe()
            // A rejected stream closes the read end while the writer is still active.
            _ = fcntl(pipe.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
            DispatchQueue.global().async {
                try? pipe.fileHandleForWriting.write(contentsOf: data)
                try? pipe.fileHandleForWriting.close()
            }
            let input = dup(pipe.fileHandleForReading.fileDescriptor)
            try pipe.fileHandleForReading.close()
            return try SpoolStager.stageStream(input, filename: "out.bin", layout: layout, policy: policy)
        }

        let payload = Data((0..<limit).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        let batch = try stage(payload)
        let ref = try XCTUnwrap(batch.refs.first)
        XCTAssertEqual(batch.refs.count, 1)
        XCTAssertEqual(ref.filename, "out.bin")
        XCTAssertEqual(ref.size, UInt64(limit))
        XCTAssertEqual(ref.method, .copy)
        let path = "\(layout.stagingDir)/\(batch.batchId.uuidString)/\(ref.objectId.uuidString)/out.bin"
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: path)), payload)
        var info = stat()
        XCTAssertEqual(lstat(path, &info), 0)
        XCTAssertEqual(info.st_mode & 0o777, 0o400)
        XCTAssertEqual(lstat((path as NSString).deletingLastPathComponent, &info), 0)
        XCTAssertEqual(info.st_mode & 0o777, 0o700)
        batch.cleanup()

        for rejected in [Data(), payload + [0]] {
            XCTAssertThrowsError(try stage(rejected)) {
                XCTAssertEqual(($0 as? PathFailure)?.failure, .rejected)
            }
            XCTAssertEqual(try files.contentsOfDirectory(atPath: layout.stagingDir), [])
        }
    }

    func testSourceIndependence() throws {
        let src = root + "/indep.txt"
        let hard = root + "/indep-hard.txt"
        let orig = Data("original-bytes\n".utf8)
        try orig.write(to: URL(fileURLWithPath: src))
        XCTAssertEqual(link(src, hard), 0)

        let shelf = Shelf(layout: layout)
        _ = try stageAndCommit([src], shelf: shelf)
        let stagedURL = try XCTUnwrap(shelf.items.first?.url)

        try Data("hardlink-edit\n".utf8).write(to: URL(fileURLWithPath: hard))
        try Data("in-place-edit\n".utf8).write(to: URL(fileURLWithPath: src))
        let tmp = root + "/indep.tmp"
        try Data("atomic-replace\n".utf8).write(to: URL(fileURLWithPath: tmp))
        XCTAssertEqual(rename(tmp, src), 0)
        try files.removeItem(atPath: src)
        try files.removeItem(atPath: hard)

        XCTAssertEqual(try Data(contentsOf: stagedURL), orig)
        var st = stat()
        XCTAssertEqual(lstat(stagedURL.path, &st), 0)
        XCTAssertEqual(st.st_nlink, 1)
    }

    func testIPCInjectionAndSpoolBoundaryEscapes() throws {
        for badName in ["../secret", "a/b", "../\u{0301}name", ".", "..", "", "bad\0name",
                        String(repeating: "a", count: 256)] {
            let ref = StagedRef(objectId: UUID(), filename: badName, size: 1, method: .clone)
            XCTAssertThrowsError(try Request(op: .add, batchId: UUID(), objects: [ref])) {
                XCTAssertEqual($0 as? Failure, .rejected)
            }
        }
        let dupID = UUID()
        let refs = [
            StagedRef(objectId: dupID, filename: "a.txt", size: 1, method: .clone),
            StagedRef(objectId: dupID, filename: "b.txt", size: 1, method: .clone),
        ]
        XCTAssertThrowsError(try Request(op: .add, batchId: UUID(), objects: refs)) {
            XCTAssertEqual($0 as? Failure, .rejected)
        }

        // Crafted staging directories must be rejected by validateBatchOffMain.
        try layout.ensureSpoolDirs()
        let outside = root + "/outside.txt"
        try "secret".write(toFile: outside, atomically: true, encoding: .utf8)
        XCTAssertEqual(chmod(outside, 0o400), 0)
        let outsideDir = root + "/outside-dir"
        try files.createDirectory(atPath: outsideDir, withIntermediateDirectories: false)
        try "x".write(toFile: outsideDir + "/x.txt", atomically: true, encoding: .utf8)
        XCTAssertEqual(chmod(outsideDir + "/x.txt", 0o400), 0)

        let cases: [(String, UInt64, (String, String) throws -> Void)] = [
            ("symlink_file", 6, { odir, fn in
                try self.files.createDirectory(atPath: odir, withIntermediateDirectories: false)
                XCTAssertEqual(chmod(odir, 0o700), 0)
                try self.files.createSymbolicLink(atPath: odir + "/" + fn, withDestinationPath: outside)
            }),
            ("symlink_obj_dir", 1, { odir, _ in
                try self.files.createSymbolicLink(atPath: odir, withDestinationPath: outsideDir)
            }),
            ("hardlink_nlink2", 6, { odir, fn in
                try self.files.createDirectory(atPath: odir, withIntermediateDirectories: false)
                XCTAssertEqual(chmod(odir, 0o700), 0)
                XCTAssertEqual(link(outside, odir + "/" + fn), 0)
            }),
            ("bad_mode_0644", 3, { odir, fn in
                try self.files.createDirectory(atPath: odir, withIntermediateDirectories: false)
                XCTAssertEqual(chmod(odir, 0o700), 0)
                try "abc".write(toFile: odir + "/" + fn, atomically: true, encoding: .utf8)
                XCTAssertEqual(chmod(odir + "/" + fn, 0o644), 0)
            }),
            ("dir_not_file", 0, { odir, fn in
                try self.files.createDirectory(atPath: odir, withIntermediateDirectories: false)
                XCTAssertEqual(chmod(odir, 0o700), 0)
                try self.files.createDirectory(atPath: odir + "/" + fn, withIntermediateDirectories: false)
                XCTAssertEqual(chmod(odir + "/" + fn, 0o700), 0)
            }),
            ("fifo_special", 0, { odir, fn in
                try self.files.createDirectory(atPath: odir, withIntermediateDirectories: false)
                XCTAssertEqual(chmod(odir, 0o700), 0)
                XCTAssertEqual(mkfifo(odir + "/" + fn, 0o400), 0)
            }),
            ("extra_sibling", 3, { odir, fn in
                try self.files.createDirectory(atPath: odir, withIntermediateDirectories: false)
                XCTAssertEqual(chmod(odir, 0o700), 0)
                try "abc".write(toFile: odir + "/" + fn, atomically: true, encoding: .utf8)
                XCTAssertEqual(chmod(odir + "/" + fn, 0o400), 0)
                try "extra".write(toFile: odir + "/extra", atomically: true, encoding: .utf8)
                XCTAssertEqual(chmod(odir + "/extra", 0o400), 0)
            }),
            ("wrong_size", 99, { odir, fn in
                try self.files.createDirectory(atPath: odir, withIntermediateDirectories: false)
                XCTAssertEqual(chmod(odir, 0o700), 0)
                try "abc".write(toFile: odir + "/" + fn, atomically: true, encoding: .utf8)
                XCTAssertEqual(chmod(odir + "/" + fn, 0o400), 0)
            }),
        ]

        for (label, size, setup) in cases {
            let bid = UUID()
            let oid = UUID()
            let bdir = layout.stagingDir + "/" + bid.uuidString
            try files.createDirectory(atPath: bdir, withIntermediateDirectories: false)
            XCTAssertEqual(chmod(bdir, 0o700), 0)
            let odir = bdir + "/" + oid.uuidString
            try setup(odir, "x.txt")

            let ref = StagedRef(objectId: oid, filename: "x.txt", size: size, method: .clone)
            XCTAssertThrowsError(
                try Shelf.validateBatchOffMain(batchId: bid, refs: [ref], layout: layout),
                "Expected rejection for \(label)"
            ) {
                XCTAssertEqual(($0 as? PathFailure)?.failure, .rejected, label)
            }
        }
    }

    func testAtomicRollbackOnPartialBatchFailure() throws {
        let ok = root + "/ok.txt"
        try "ok".write(toFile: ok, atomically: true, encoding: .utf8)
        let sources = try SpoolStager.openAndValidateSources([ok], cwd: root)
        let batch = try SpoolStager.stageBatch(sources: sources, layout: layout)
        defer { batch.cleanup() }

        let bogusRef = StagedRef(objectId: UUID(), filename: "bogus.txt", size: 5, method: .clone)
        let req = try Request(op: .add, batchId: batch.batchId, objects: batch.refs + [bogusRef])
        XCTAssertThrowsError(try Change(req, layout: layout)) {
            XCTAssertEqual(($0 as? PathFailure)?.failure, .rejected)
            XCTAssertEqual(($0 as? PathFailure)?.index, 1)
        }
        let objects = (try? files.contentsOfDirectory(atPath: layout.objectsDir)) ?? []
        XCTAssertTrue(objects.isEmpty)
    }

    func testRetentionGraceAndActiveDragPinning() throws {
        let policy = SpoolPolicy(retentionGrace: 1.0)
        let shelf = Shelf(layout: layout, policy: policy)
        let src = root + "/drag.txt"
        try "drag-payload".write(toFile: src, atomically: true, encoding: .utf8)

        let t0 = Date(timeIntervalSince1970: 1000)
        _ = try stageAndCommit([src], shelf: shelf, policy: policy)
        let item = try XCTUnwrap(shelf.items.first)
        let stagedPath = item.url.path

        // Active drag pins object across clear and past retentionGrace.
        shelf.beginDrag(ids: [item.id])
        _ = try shelf.commit(Change(Request(nonAddArguments: ["clear"]), layout: layout), now: t0)
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertEqual(shelf.retiredCount, 1)

        shelf.sweepRetired(now: t0.addingTimeInterval(5.0))
        XCTAssertTrue(files.fileExists(atPath: stagedPath))
        XCTAssertEqual(shelf.retiredCount, 1)

        // End drag (drop or Esc cancel): post-drag grace holds object until retentionGrace elapses.
        let tEnd = t0.addingTimeInterval(6.0)
        shelf.endDrag(ids: [item.id], now: tEnd)
        shelf.sweepRetired(now: tEnd.addingTimeInterval(0.5))
        XCTAssertTrue(files.fileExists(atPath: stagedPath))

        shelf.sweepRetired(now: tEnd.addingTimeInterval(1.1))
        XCTAssertFalse(files.fileExists(atPath: stagedPath))
        XCTAssertEqual(shelf.retiredCount, 0)
    }

    func testOrphanCollectionStartupRecoveryAndShutdownCleanup() throws {
        try layout.ensureSpoolDirs()
        let shelf = Shelf(layout: layout, policy: SpoolPolicy(stagingLocklessGrace: 5.0))

        // Locked staging dir must NOT be swept; unlocked dir MUST be swept.
        let lockedBatch = layout.stagingDir + "/" + UUID().uuidString
        try files.createDirectory(atPath: lockedBatch, withIntermediateDirectories: false)
        let lockPath = lockedBatch + "/.lock"
        let lockFD = open(lockPath, O_RDWR | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        XCTAssertGreaterThanOrEqual(lockFD, 0)
        XCTAssertEqual(flock(lockFD, LOCK_EX | LOCK_NB), 0)
        defer { close(lockFD) }

        let unlockedBatch = layout.stagingDir + "/" + UUID().uuidString
        try files.createDirectory(atPath: unlockedBatch, withIntermediateDirectories: false)
        let unlockedLock = unlockedBatch + "/.lock"
        let uFD = open(unlockedLock, O_RDWR | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        XCTAssertGreaterThanOrEqual(uFD, 0)
        close(uFD)

        // Fresh lockless staging dir preserved; old lockless dir swept.
        let freshLockless = layout.stagingDir + "/" + UUID().uuidString
        try files.createDirectory(atPath: freshLockless, withIntermediateDirectories: false)

        let now = Date()
        shelf.sweepStagingOrphans(now: now)
        XCTAssertTrue(files.fileExists(atPath: lockedBatch))
        XCTAssertFalse(files.fileExists(atPath: unlockedBatch))
        XCTAssertTrue(files.fileExists(atPath: freshLockless))

        shelf.sweepStagingOrphans(now: now.addingTimeInterval(6.0))
        XCTAssertFalse(files.fileExists(atPath: freshLockless))

        // Unrelated sibling in root must survive startupRecovery, while orphaned objects/ are swept.
        let sibling = layout.root + "/keep-me.txt"
        try "sibling".write(toFile: sibling, atomically: true, encoding: .utf8)
        let orphanObj = layout.objectsDir + "/" + UUID().uuidString
        try files.createDirectory(atPath: orphanObj, withIntermediateDirectories: false)
        try "orphan".write(toFile: orphanObj + "/a.txt", atomically: true, encoding: .utf8)

        shelf.startupRecovery()
        XCTAssertTrue(files.fileExists(atPath: sibling))
        XCTAssertEqual(try String(contentsOfFile: sibling), "sibling")
        XCTAssertFalse(files.fileExists(atPath: orphanObj))

        // Normal shutdown cleanup removes admitted objects.
        let src = root + "/live.txt"
        try "live".write(toFile: src, atomically: true, encoding: .utf8)
        _ = try stageAndCommit([src], shelf: shelf)
        let liveObjPath = try XCTUnwrap(shelf.items.first?.url.path)
        XCTAssertTrue(files.fileExists(atPath: liveObjPath))
        shelf.shutdownCleanup()
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertFalse(files.fileExists(atPath: liveObjPath))
    }

    func testSweepDoesNotRemoveBatchWhileItsLockIsBeingCreated() throws {
        try layout.ensureSpoolDirs()
        let stagingFD = open(layout.stagingDir, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        XCTAssertGreaterThanOrEqual(stagingFD, 0)
        defer { close(stagingFD) }
        XCTAssertEqual(flock(stagingFD, LOCK_SH), 0)

        let batch = layout.stagingDir + "/" + UUID().uuidString
        try files.createDirectory(atPath: batch, withIntermediateDirectories: false)
        let lockFD = open(batch + "/.lock", O_RDWR | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        XCTAssertGreaterThanOrEqual(lockFD, 0)
        defer { close(lockFD) }

        let shelf = Shelf(layout: layout)
        shelf.sweepStagingOrphans()
        XCTAssertTrue(files.fileExists(atPath: batch + "/.lock"))
        XCTAssertEqual(flock(lockFD, LOCK_EX | LOCK_NB), 0)
        XCTAssertEqual(flock(stagingFD, LOCK_UN), 0)
        shelf.sweepStagingOrphans()
        XCTAssertTrue(files.fileExists(atPath: batch + "/.lock"))
        XCTAssertEqual(flock(lockFD, LOCK_UN), 0)
        shelf.sweepStagingOrphans()
        XCTAssertFalse(files.fileExists(atPath: batch))
    }

    func testLogicalByteQuota() throws {
        let policy = SpoolPolicy(maxTotalBytes: 1024, retentionGrace: 1.0)
        let shelf = Shelf(layout: layout, policy: policy)
        let src = root + "/q600.bin"
        try Data(repeating: 0x5A, count: 600).write(to: URL(fileURLWithPath: src))

        let t0 = Date(timeIntervalSince1970: 2000)
        let s1 = try SpoolStager.openAndValidateSources([src], cwd: root, policy: policy)
        let b1 = try SpoolStager.stageBatch(sources: s1, layout: layout, policy: policy)
        defer { b1.cleanup() }
        _ = try shelf.commit(Change(Request(op: .add, batchId: b1.batchId, objects: b1.refs), layout: layout), now: t0)
        XCTAssertEqual(shelf.activeBytes, 600)

        // Second 600 B exceeds 1024 B while active.
        let s2 = try SpoolStager.openAndValidateSources([src], cwd: root, policy: policy)
        let b2 = try SpoolStager.stageBatch(sources: s2, layout: layout, policy: policy)
        defer { b2.cleanup() }
        XCTAssertThrowsError(
            try shelf.commit(Change(Request(op: .add, batchId: b2.batchId, objects: b2.refs), layout: layout), now: t0)
        ) {
            XCTAssertEqual($0 as? Failure, .rejected)
        }

        // Retired object still counts against quota during retention grace.
        _ = try shelf.commit(Change(Request(nonAddArguments: ["clear"]), layout: layout), now: t0)
        XCTAssertEqual(shelf.retiredBytes, 600)
        XCTAssertThrowsError(
            try shelf.commit(Change(Request(op: .add, batchId: b2.batchId, objects: b2.refs), layout: layout), now: t0)
        ) {
            XCTAssertEqual($0 as? Failure, .rejected)
        }

        // After retention grace, commit sweeps retired and succeeds.
        _ = try shelf.commit(
            Change(Request(op: .add, batchId: b2.batchId, objects: b2.refs), layout: layout),
            now: t0.addingTimeInterval(1.5)
        )
        XCTAssertEqual(shelf.activeBytes, 600)
        XCTAssertEqual(shelf.retiredBytes, 0)
    }

    func testOpenAndValidateSourcesNoFollowRejectsSymlink() throws {
        let target = root + "/regular.txt"
        try "hello".write(toFile: target, atomically: true, encoding: .utf8)
        let link = root + "/link.txt"
        try files.createSymbolicLink(atPath: link, withDestinationPath: target)

        let regular = try SpoolStager.openAndValidateSources(
            [SpoolStager.SourceInput(path: target, followSymlinks: false)],
            cwd: root
        )
        XCTAssertEqual(regular.count, 1)
        for src in regular { close(src.fd) }

        XCTAssertThrowsError(try SpoolStager.openAndValidateSources(
            [SpoolStager.SourceInput(path: link, followSymlinks: false)],
            cwd: root
        )) {
            XCTAssertEqual(($0 as? PathFailure)?.failure, .rejected)
            XCTAssertEqual(($0 as? PathFailure)?.index, 0)
        }
    }

    func testPromiseStagingAreaVerificationLifecycleAndOrphanRecovery() throws {
        let policy = SpoolPolicy(stagingLocklessGrace: 5.0)
        XCTAssertEqual(policy.promiseTimeout, 30.0)
        let shelf = Shelf(layout: layout, policy: policy)

        let area = try SpoolStager.createPromiseStagingArea(layout: layout)
        let incoming = area.incomingURL
        var dirStat = stat()
        XCTAssertEqual(lstat(incoming.path, &dirStat), 0)
        XCTAssertEqual(dirStat.st_mode & 0o777, 0o700)

        let validFile = incoming.appendingPathComponent("promised.txt")
        try "promised-bytes".write(to: validFile, atomically: true, encoding: .utf8)
        let verifiedPath = try area.verifyPromisedFile(validFile)
        XCTAssertEqual(verifiedPath, incoming.path + "/promised.txt")

        let outside = root + "/outside.txt"
        try "outside".write(toFile: outside, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try area.verifyPromisedFile(URL(fileURLWithPath: outside))) {
            XCTAssertEqual($0 as? Failure, .rejected)
        }

        let sym = incoming.appendingPathComponent("sym.txt")
        try files.createSymbolicLink(atPath: sym.path, withDestinationPath: outside)
        XCTAssertThrowsError(try area.verifyPromisedFile(sym)) {
            XCTAssertEqual($0 as? Failure, .rejected)
        }

        let hard = incoming.appendingPathComponent("hard.txt")
        XCTAssertEqual(link(outside, hard.path), 0)
        XCTAssertThrowsError(try area.verifyPromisedFile(hard)) {
            XCTAssertEqual($0 as? Failure, .rejected)
        }

        let subdir = incoming.appendingPathComponent("folder")
        try files.createDirectory(at: subdir, withIntermediateDirectories: false)
        XCTAssertThrowsError(try area.verifyPromisedFile(subdir)) {
            XCTAssertEqual($0 as? Failure, .rejected)
        }

        let remoteHost = try XCTUnwrap(URL(string: "file://otherhost" + validFile.path))
        XCTAssertThrowsError(try area.verifyPromisedFile(remoteHost)) {
            XCTAssertEqual($0 as? Failure, .rejected)
        }

        // Live locked area must survive sweepStagingOrphans.
        let batchPath = layout.stagingDir + "/" + area.batchId.uuidString
        shelf.sweepStagingOrphans(now: Date())
        XCTAssertTrue(files.fileExists(atPath: batchPath))

        // Cleanup removes batch directory and is idempotent.
        area.cleanup()
        area.cleanup()
        XCTAssertFalse(files.fileExists(atPath: batchPath))

        // Simulate crashed area whose .lock is unlocked: sweepStagingOrphans cleans it.
        let orphanArea = try SpoolStager.createPromiseStagingArea(layout: layout)
        let orphanBatchPath = layout.stagingDir + "/" + orphanArea.batchId.uuidString
        let lockPath = orphanBatchPath + "/.lock"
        let nestedDir = orphanArea.incomingURL.appendingPathComponent(
            (0..<12).map { "d\($0)" }.joined(separator: "/")
        )
        try files.createDirectory(at: nestedDir, withIntermediateDirectories: true)
        try "x".write(to: nestedDir.appendingPathComponent("file.txt"), atomically: true, encoding: .utf8)
        XCTAssertTrue(files.fileExists(atPath: lockPath))
        // Copy batch to a sibling dir with unlocked .lock so orphanArea keeps owning its own lock until cleanup.
        let crashedId = UUID().uuidString
        let crashedPath = layout.stagingDir + "/" + crashedId
        try files.copyItem(atPath: orphanBatchPath, toPath: crashedPath)
        orphanArea.cleanup()
        XCTAssertTrue(files.fileExists(atPath: crashedPath))
        shelf.sweepStagingOrphans(now: Date())
        XCTAssertFalse(files.fileExists(atPath: crashedPath))
    }
}
