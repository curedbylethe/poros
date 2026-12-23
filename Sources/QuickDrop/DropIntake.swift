import AppKit
import Foundation
import PorosCore

protocol FilePromiseReceiving: AnyObject {
    var fileNames: [String] { get }
    func receivePromisedFiles(
        atDestination destinationDir: URL,
        options: [AnyHashable: Any],
        operationQueue: OperationQueue,
        reader: @escaping (URL, Error?) -> Void
    )
}

extension NSFilePromiseReceiver: FilePromiseReceiving {}

enum DropPayloadItem {
    case localURL(URL)
    case promise(FilePromiseReceiving)
}

struct DropAlertContent: Equatable {
    let title: String
    let message: String
}

private enum DropError: Error {
    case invalidLocalURL
    case tooManyItems(max: Int)
    case tooManyPromises(max: Int)
    case promiseTimedOut
    case promiseFailed(Error)
    case promiseCancelled
    case unsafePromisedFile
}

final class DropIntake {
    weak var shelf: Shelf?
    var onStagingStateChange: ((Bool) -> Void)?
    var onError: (DropAlertContent) -> Void = DropIntake.presentAlert

    private var activeDrops = 0
    private var activeCoordinators: [UUID: PromiseBatchCoordinator] = [:]
    private let coordinatorsLock = NSLock()
    private let promiseQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "poros.drop-promises"
        queue.qualityOfService = .userInitiated
        queue.maxConcurrentOperationCount = OperationQueue.defaultMaxConcurrentOperationCount
        return queue
    }()
    let workQueue = DispatchQueue(label: "poros.drop-intake", qos: .userInitiated) // internal for tests

    static var draggedTypes: [NSPasteboard.PasteboardType] {
        NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) } + [.fileURL]
    }

    static func canAccept(_ info: NSDraggingInfo) -> Bool {
        guard info.draggingSource == nil else { return false }
        guard info.draggingSourceOperationMask.contains(.copy) else {
            return false
        }
        return info.draggingPasteboard.canReadObject(
            forClasses: [NSFilePromiseReceiver.self, NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        )
    }

    static func extractPayload(from pasteboard: NSPasteboard) -> [DropPayloadItem] {
        guard let objects = pasteboard.readObjects(
            forClasses: [NSFilePromiseReceiver.self, NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) else {
            return []
        }
        return objects.compactMap { object in
            if let receiver = object as? NSFilePromiseReceiver {
                return .promise(receiver)
            }
            if let url = object as? URL, url.isFileURL {
                return .localURL(url)
            }
            if let url = object as? NSURL, url.isFileURL {
                return .localURL(url as URL)
            }
            return nil
        }
    }

    @discardableResult
    func performDrop(_ info: NSDraggingInfo, completion: ((Result<Int, Error>) -> Void)? = nil) -> Bool {
        guard shelf != nil, Self.canAccept(info) else { return false }
        let payload = Self.extractPayload(from: info.draggingPasteboard)
        guard !payload.isEmpty else { return false }
        stagePayload(payload, completion: completion)
        return true
    }

    func stagePayload(_ payload: [DropPayloadItem], completion: ((Result<Int, Error>) -> Void)? = nil) {
        guard let shelf else { return }
        let layout = shelf.layout
        let policy = shelf.policy

        guard payload.count <= policy.maxOperands else {
            let error = DropError.tooManyItems(max: policy.maxOperands)
            reportFailure(error, completion: completion)
            return
        }
        let promiseCount = payload.reduce(0) { count, item in
            if case .promise = item { return count + 1 }
            return count
        }
        guard promiseCount <= policy.maxBatchEntries else {
            let error = DropError.tooManyPromises(max: policy.maxBatchEntries)
            reportFailure(error, completion: completion)
            return
        }
        // Reject a bad local URL before invoking promises the user would wait on.
        do {
            for item in payload {
                if case .localURL(let url) = item { _ = try Self.resolveLocalURL(url) }
            }
        } catch {
            reportFailure(error, completion: completion)
            return
        }

        beginStagingActivity()

        if promiseCount == 0 {
            workQueue.async { [weak self, weak shelf] in
                guard let self, let shelf else {
                    self?.finishStagingActivity()
                    return
                }
                do {
                    let inputs = try Self.resolveLocalInputs(payload)
                    self.stageAndCommit(
                        inputs: inputs,
                        layout: layout,
                        policy: policy,
                        shelf: shelf,
                        promiseArea: nil,
                        completion: completion
                    )
                } catch {
                    self.finishStagingActivity()
                    self.reportFailure(error, completion: completion)
                }
            }
            return
        }

        // Register NSFilePromiseReceiver synchronously while the active drag session is alive.
        let area: SpoolStager.PromiseStagingArea
        do {
            area = try SpoolStager.createPromiseStagingArea(layout: layout)
        } catch {
            finishStagingActivity()
            reportFailure(error, completion: completion)
            return
        }

        let coordinatorID = UUID()
        let coordinator = PromiseBatchCoordinator(
            payloadCount: payload.count,
            promiseIndices: payload.enumerated().compactMap { index, item in
                if case .promise(let receiver) = item { return (index, receiver) }
                return nil
            },
            maxBatchEntries: policy.maxBatchEntries,
            promiseQueue: promiseQueue,
            timeout: policy.promiseTimeout,
            incomingURL: area.incomingURL
        ) { [weak self, weak shelf] result in
            if let self {
                self.coordinatorsLock.lock()
                self.activeCoordinators.removeValue(forKey: coordinatorID)
                self.coordinatorsLock.unlock()
            }
            guard let self, let shelf else {
                area.cleanup()
                self?.finishStagingActivity()
                return
            }
            switch result {
            case .success(let slotURLs):
                self.workQueue.async { [weak self, weak shelf] in
                    guard let self, let shelf else {
                        area.cleanup()
                        self?.finishStagingActivity()
                        return
                    }
                    do {
                        let inputs = try Self.buildInputs(
                            payload: payload,
                            slotURLs: slotURLs,
                            area: area
                        )
                        self.stageAndCommit(
                            inputs: inputs,
                            layout: layout,
                            policy: policy,
                            shelf: shelf,
                            promiseArea: area,
                            completion: completion
                        )
                    } catch {
                        area.cleanup()
                        self.finishStagingActivity()
                        self.reportFailure(error, completion: completion)
                    }
                }
            case .failure(let error):
                area.cleanup()
                self.finishStagingActivity()
                self.reportFailure(error, completion: completion)
            }
        }
        coordinatorsLock.lock()
        activeCoordinators[coordinatorID] = coordinator
        coordinatorsLock.unlock()
        coordinator.start()
    }

    private static func buildInputs(
        payload: [DropPayloadItem],
        slotURLs: [[URL]],
        area: SpoolStager.PromiseStagingArea
    ) throws -> [SpoolStager.SourceInput] {
        var inputs: [SpoolStager.SourceInput] = []
        for (index, item) in payload.enumerated() {
            switch item {
            case .localURL(let url):
                inputs.append(try resolveLocalURL(url))
            case .promise:
                for promisedURL in slotURLs[index] {
                    do {
                        let verifiedPath = try area.verifyPromisedFile(promisedURL)
                        inputs.append(SpoolStager.SourceInput(path: verifiedPath, followSymlinks: false))
                    } catch {
                        throw DropError.unsafePromisedFile
                    }
                }
            }
        }
        return inputs
    }

    private static func resolveLocalInputs(_ payload: [DropPayloadItem]) throws -> [SpoolStager.SourceInput] {
        try payload.map { item in
            guard case .localURL(let url) = item else {
                throw DropError.invalidLocalURL
            }
            return try resolveLocalURL(url)
        }
    }

    static func resolveLocalURL(_ url: URL) throws -> SpoolStager.SourceInput {
        guard url.isFileURL else { throw DropError.invalidLocalURL }
        if let host = url.host, !host.isEmpty, host.caseInsensitiveCompare("localhost") != .orderedSame {
            throw DropError.invalidLocalURL
        }
        let nsURL = url as NSURL
        let resolved: URL
        if nsURL.isFileReferenceURL() {
            guard let pathURL = nsURL.filePathURL else { throw DropError.invalidLocalURL }
            resolved = pathURL
        } else {
            resolved = nsURL.filePathURL ?? url
        }
        if let host = resolved.host, !host.isEmpty, host.caseInsensitiveCompare("localhost") != .orderedSame {
            throw DropError.invalidLocalURL
        }
        guard !resolved.path.isEmpty else { throw DropError.invalidLocalURL }
        return SpoolStager.SourceInput(path: resolved.path, followSymlinks: true)
    }

    private func stageAndCommit(
        inputs: [SpoolStager.SourceInput],
        layout: SpoolLayout,
        policy: SpoolPolicy,
        shelf: Shelf,
        promiseArea: SpoolStager.PromiseStagingArea?,
        completion: ((Result<Int, Error>) -> Void)?
    ) {
        let batch: SpoolStager.PreparedBatch
        let validated: ValidatedBatch
        do {
            let sources = try SpoolStager.openAndValidateSources(inputs, cwd: "/", policy: policy)
            batch = try SpoolStager.stageBatch(sources: sources, layout: layout, policy: policy)
            promiseArea?.cleanup()
            do {
                let candidates = try Shelf.validateBatchOffMain(
                    batchId: batch.batchId,
                    refs: batch.refs,
                    layout: layout
                )
                validated = ValidatedBatch(batchId: batch.batchId, candidates: candidates)
            } catch {
                batch.cleanup()
                throw error
            }
        } catch {
            promiseArea?.cleanup()
            finishStagingActivity()
            reportFailure(error, completion: completion)
            return
        }

        DispatchQueue.main.async { [weak self, weak shelf] in
            // Keep batch.lockFD held until Shelf.commit finishes moving staged objects.
            defer { batch.cleanup() }
            guard let self, let shelf else {
                self?.finishStagingActivity()
                return
            }
            do {
                let reply = try shelf.commit(.add(validated))
                self.finishStagingActivity()
                completion?(.success(reply.count))
            } catch {
                self.finishStagingActivity()
                self.reportFailure(error, completion: completion)
            }
        }
    }

    private func beginStagingActivity() {
        let update = { [weak self] in
            guard let self else { return }
            self.activeDrops += 1
            if self.activeDrops == 1 {
                self.onStagingStateChange?(true)
            }
        }
        if Thread.isMainThread {
            update()
        } else {
            DispatchQueue.main.async(execute: update)
        }
    }

    private func finishStagingActivity() {
        let update = { [weak self] in
            guard let self else { return }
            self.activeDrops = max(0, self.activeDrops - 1)
            if self.activeDrops == 0 {
                self.onStagingStateChange?(false)
            }
        }
        if Thread.isMainThread {
            update()
        } else {
            DispatchQueue.main.async(execute: update)
        }
    }

    private func reportFailure(_ error: Error, completion: ((Result<Int, Error>) -> Void)?) {
        let deliver = { [weak self] in
            guard let self else { return }
            if !Self.isUserCancelled(error) {
                self.onError(Self.alertContent(for: error))
            }
            completion?(.failure(error))
        }
        if Thread.isMainThread {
            deliver()
        } else {
            DispatchQueue.main.async(execute: deliver)
        }
    }

    static func isUserCancelled(_ error: Error) -> Bool {
        if case DropError.promiseCancelled = error { return true }
        let nsError = error as NSError
        return nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError
    }

    static func alertContent(for error: Error) -> DropAlertContent {
        let title = "Cannot stage dropped files"
        if let dropError = error as? DropError {
            switch dropError {
            case .invalidLocalURL:
                return DropAlertContent(title: title, message: "Only local regular files can be staged.")
            case .tooManyItems(let max):
                return DropAlertContent(title: title, message: "Too many items dropped at once (limit \(max)).")
            case .tooManyPromises(let max):
                return DropAlertContent(title: title, message: "Too many promised files dropped at once (limit \(max)).")
            case .promiseTimedOut:
                return DropAlertContent(title: title, message: "Timed out waiting for the source app to provide the dropped files.")
            case .promiseFailed(let underlying):
                return DropAlertContent(title: title, message: "The source app failed to provide the dropped files: \(underlying.localizedDescription)")
            case .promiseCancelled:
                return DropAlertContent(title: title, message: "Drop was cancelled.")
            case .unsafePromisedFile:
                return DropAlertContent(title: title, message: "A promised file failed safety validation and was rejected.")
            }
        }
        if let pathError = error as? PathFailure {
            if pathError.timedOut {
                return DropAlertContent(title: title, message: "Timed out waiting for folder permission to read a dropped file.")
            }
            return DropAlertContent(title: title, message: pathError.failure.message)
        }
        if let failure = error as? Failure {
            return DropAlertContent(title: title, message: failure.message)
        }
        return DropAlertContent(title: title, message: error.localizedDescription)
    }

    private static func presentAlert(_ content: DropAlertContent) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = content.title
        alert.informativeText = content.message
        alert.addButton(withTitle: "OK")
        // RunLoop, not DispatchQueue.main: a modal alert must not starve main-queue socket replies.
        RunLoop.main.perform { alert.runModal() }
    }
}

private final class PromiseBatchCoordinator: @unchecked Sendable {
    private let lock = NSLock()
    private let promisedSlots: [(index: Int, receiver: FilePromiseReceiving)]
    private let maxBatchEntries: Int
    private let promiseQueue: OperationQueue
    private let timeout: TimeInterval
    private let incomingURL: URL
    private let finish: (Result<[[URL]], Error>) -> Void

    private var slotURLs: [[URL]]
    private var totalExpected = 0
    private var completedCallbacks = 0
    private var registrationComplete = false
    private var finalized = false
    private var firstError: Error?
    private var timeoutWorkItem: DispatchWorkItem?

    init(
        payloadCount: Int,
        promiseIndices: [(index: Int, receiver: FilePromiseReceiving)],
        maxBatchEntries: Int,
        promiseQueue: OperationQueue,
        timeout: TimeInterval,
        incomingURL: URL,
        finish: @escaping (Result<[[URL]], Error>) -> Void
    ) {
        self.promisedSlots = promiseIndices
        self.maxBatchEntries = maxBatchEntries
        self.promiseQueue = promiseQueue
        self.timeout = timeout
        self.incomingURL = incomingURL
        self.finish = finish
        self.slotURLs = Array(repeating: [], count: payloadCount)
    }

    func start() {
        lock.lock()
        totalExpected = promisedSlots.count
        let timer = DispatchWorkItem { [weak self] in
            self?.handleTimeout()
        }
        timeoutWorkItem = timer
        lock.unlock()

        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + timeout, execute: timer)

        for (slotIndex, receiver) in promisedSlots {
            receiver.receivePromisedFiles(
                atDestination: incomingURL,
                options: [:],
                operationQueue: promiseQueue
            ) { [weak self] url, error in
                self?.recordCallback(slotIndex: slotIndex, url: url, error: error)
            }
            let extra = max(0, receiver.fileNames.count - 1)
            if extra > 0 {
                lock.lock()
                totalExpected += extra
                lock.unlock()
            }
        }

        var outcome: Result<[[URL]], Error>?
        lock.lock()
        registrationComplete = true
        outcome = finalizeLockedIfReady()
        lock.unlock()

        if let outcome {
            finish(outcome)
        }
    }

    private func recordCallback(slotIndex: Int, url: URL, error: Error?) {
        var outcome: Result<[[URL]], Error>?
        lock.lock()
        if finalized {
            lock.unlock()
            return
        }
        completedCallbacks += 1
        if let error {
            let mapped: Error = DropIntake.isUserCancelled(error)
                ? DropError.promiseCancelled
                : DropError.promiseFailed(error)
            if firstError == nil || (DropIntake.isUserCancelled(firstError!) && !DropIntake.isUserCancelled(mapped)) {
                firstError = mapped
            }
        } else {
            slotURLs[slotIndex].append(url)
        }
        outcome = finalizeLockedIfReady()
        lock.unlock()

        if let outcome {
            finish(outcome)
        }
    }

    private func handleTimeout() {
        var shouldFinish = false
        lock.lock()
        if !finalized {
            finalized = true
            timeoutWorkItem = nil
            shouldFinish = true
        }
        lock.unlock()

        if shouldFinish {
            finish(.failure(DropError.promiseTimedOut))
        }
    }

    private func finalizeLockedIfReady() -> Result<[[URL]], Error>? {
        guard !finalized, registrationComplete, completedCallbacks >= totalExpected else {
            return nil
        }
        finalized = true
        let timer = timeoutWorkItem
        timeoutWorkItem = nil
        let capturedError = firstError
        let capturedSlotURLs = slotURLs
        timer?.cancel()

        if let capturedError {
            return .failure(capturedError)
        }

        let deliveredPromiseCount = capturedSlotURLs.reduce(0) { $0 + $1.count }
        guard deliveredPromiseCount <= maxBatchEntries else {
            return .failure(DropError.tooManyPromises(max: maxBatchEntries))
        }

        return .success(capturedSlotURLs)
    }
}
