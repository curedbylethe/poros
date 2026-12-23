import Darwin
import Foundation

package let protocolVersion = 4

package enum Failure: Int32, Error, Codable {
    case usage = 2, missing, denied, unavailable, incompatible, rejected, unknown

    package var message: String {
        switch self {
        case .usage: return "Invalid arguments. See poros --help."
        case .missing: return "Path or object does not exist."
        case .denied: return "Cannot access path."
        case .unavailable: return "Poros service unavailable or unsafe endpoint."
        case .incompatible: return "Incompatible Poros protocol."
        case .rejected: return "Invalid request, unsupported file type, volume, or size limit exceeded."
        case .unknown: return "Reply lost or invalid. Check poros list before retrying."
        }
    }
}

package enum Operation: String, Codable { case add, list, clear, show, hide, remove, status, put }

package enum StageMethod: String, Codable, Equatable { case clone, copy }

package enum ServiceError: String, Error {
    case starting = "Service starting or readiness timed out."
    case busy = "Service busy."
    case unsafe = "Unsafe endpoint or unexpected running application."
    case launch = "Cannot launch paired Poros.app."
    case quit = "Cannot quit paired Poros.app or termination timed out."
}

package struct StagedRef: Codable, Equatable {
    package let objectId: UUID
    package let filename: String
    package let size: UInt64
    package let method: StageMethod

    package init(objectId: UUID, filename: String, size: UInt64, method: StageMethod) {
        self.objectId = objectId
        self.filename = filename
        self.size = size
        self.method = method
    }
}

package struct ListedItem: Codable, Equatable {
    package let id: UUID
    package let name: String
    package let size: UInt64
    package let method: StageMethod

    package init(id: UUID, name: String, size: UInt64, method: StageMethod) {
        self.id = id
        self.name = name
        self.size = size
        self.method = method
    }
}

package struct Request: Codable {
    package let v: Int
    package let op: Operation
    package let token: UUID
    package let batchId: UUID?
    package let objects: [StagedRef]?
    package let id: UUID?
    package let selection: PutSelection?

    package static let limit = 128 * 1024

    package static func stdinPaths(_ data: Data) throws -> [String] {
        guard data.count <= limit else { throw Failure.rejected }
        guard data.last == 0 else { throw Failure.usage }
        let fields = data.dropLast().split(separator: 0, omittingEmptySubsequences: false)
        guard fields.count <= SpoolPolicy.defaultPolicy.maxOperands else { throw Failure.rejected }
        return try fields.map {
            guard !$0.isEmpty, let path = String(bytes: $0, encoding: .utf8) else { throw Failure.usage }
            return path
        }
    }

    /// Returns the entry name for `--stdin --name NAME`, or nil for the other `add` forms.
    package static func parseStdinName(_ arguments: ArraySlice<String>) throws -> String? {
        guard arguments.first == "--stdin" || arguments.first == "--name" else { return nil }
        let args = Array(arguments)
        guard args.count == 3 else { throw Failure.usage }
        let name: String
        switch (args[0], args[1], args[2]) {
        case ("--stdin", "--name", let value), ("--name", let value, "--stdin"): name = value
        default: throw Failure.usage
        }
        guard SpoolLayout.isValidFilename(name) else { throw Failure.usage }
        return name
    }

    package static func parseAddOperands(_ arguments: ArraySlice<String>) throws -> [String] {
        var operands = arguments
        if operands.first == "--" {
            operands = operands.dropFirst()
        } else if operands.contains(where: { $0.hasPrefix("-") }) {
            throw Failure.usage
        }
        guard !operands.isEmpty, !operands.contains("") else { throw Failure.usage }
        guard operands.count <= SpoolPolicy.defaultPolicy.maxOperands else { throw Failure.rejected }
        return Array(operands)
    }

    package init(
        op: Operation, batchId: UUID? = nil, objects: [StagedRef]? = nil,
        id: UUID? = nil, selection: PutSelection? = nil
    ) throws {
        self.v = protocolVersion
        self.op = op
        self.token = UUID()
        self.batchId = batchId
        self.objects = objects
        self.id = id
        self.selection = selection
        try validate()
    }

    package init(nonAddArguments arguments: [String]) throws {
        guard let first = arguments.first, let operation = Operation(rawValue: first), operation != .add else {
            throw Failure.usage
        }
        var operands = arguments.dropFirst()
        let parsedID: UUID?
        if operation == .remove {
            guard operands.count == 1, let value = UUID(uuidString: operands.first!) else { throw Failure.usage }
            parsedID = value
            operands = []
        } else {
            parsedID = nil
        }
        if ((operation == .list || operation == .status) && operands == ["--json"])
            || (operation == .list && operands == ["--numbered"]) {
            operands = []
        }
        guard operands.isEmpty else { throw Failure.usage }
        try self.init(op: operation, id: parsedID)
    }

    package func validate() throws {
        guard v == protocolVersion else { throw Failure.incompatible }
        guard op == .put || selection == nil else { throw Failure.usage }
        switch op {
        case .add:
            guard batchId != nil, id == nil, let objects,
                  (1...SpoolPolicy.defaultPolicy.maxBatchEntries).contains(objects.count) else {
                throw Failure.rejected
            }
            var seen = Set<UUID>()
            for obj in objects {
                guard seen.insert(obj.objectId).inserted,
                      SpoolLayout.isValidFilename(obj.filename) else {
                    throw Failure.rejected
                }
            }
        case .remove:
            guard id != nil, batchId == nil, objects == nil else { throw Failure.usage }
        case .put:
            guard id == nil, batchId == nil, objects == nil, let selection else { throw Failure.usage }
            try selection.validate()
        case .list, .clear, .status, .show, .hide:
            guard id == nil, batchId == nil, objects == nil else { throw Failure.usage }
        }
    }
}

package struct Reply: Codable {
    package var v = protocolVersion
    package var token: UUID?
    package var busy: Bool?
    package var failedIndex: Int?
    package var items: [ListedItem] = []
    package var count = 0
    package var running = true
    package var error: Failure?

    package init(
        v: Int = protocolVersion,
        token: UUID? = nil,
        busy: Bool? = nil,
        failedIndex: Int? = nil,
        items: [ListedItem] = [],
        count: Int = 0,
        running: Bool = true,
        error: Failure? = nil
    ) {
        self.v = v
        self.token = token
        self.busy = busy
        self.failedIndex = failedIndex
        self.items = items
        self.count = count
        self.running = running
        self.error = error
    }
}

package struct PathFailure: Error {
    package let failure: Failure
    package let index: Int
    package let timedOut: Bool

    package init(failure: Failure, index: Int, timedOut: Bool = false) {
        self.failure = failure
        self.index = index
        self.timedOut = timedOut
    }
}
