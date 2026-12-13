import Combine
import Foundation

package enum Failure: Int32, Error, Codable {
    case usage = 2, missing, denied, unavailable, incompatible, rejected, unknown

    package var message: String {
        switch self {
        case .usage: return "Invalid arguments. See poros --help."
        case .missing: return "Path or symlink target does not exist."
        case .denied: return "Cannot access path."
        case .unavailable: return "Poros service unavailable or unsafe endpoint."
        case .incompatible: return "Incompatible Poros protocol."
        case .rejected: return "Invalid request, unsupported file type or volume, or size limit exceeded."
        case .unknown: return "Reply lost or invalid. Check poros list before retrying."
        }
    }
}

package enum Operation: String, Codable { case add, list, clear, show, hide, remove, status }

package enum ServiceError: String, Error {
    case starting = "Service starting or readiness timed out."
    case busy = "Service busy."
    case unsafe = "Unsafe endpoint or unexpected running application."
    case launch = "Cannot locate or launch paired Poros.app. Check the installation."
}

package struct Request: Codable {
    let v: Int
    package let op: Operation
    package let paths: [String]
    let id: UUID?
    let token: UUID

    package static let limit = 128 * 1024

    package static func stdinPaths(_ data: Data) throws -> [String] {
        guard data.count <= limit else { throw Failure.rejected }
        guard data.last == 0 else { throw Failure.usage }
        let fields = data.dropLast().split(separator: 0, omittingEmptySubsequences: false)
        guard fields.count <= 256 else { throw Failure.rejected }
        return try fields.map {
            guard !$0.isEmpty, let path = String(bytes: $0, encoding: .utf8) else { throw Failure.usage }
            return path
        }
    }

    package init(_ arguments: [String], cwd: String = FileManager.default.currentDirectoryPath) throws {
        guard let first = arguments.first, let operation = Operation(rawValue: first) else {
            throw Failure.usage
        }
        v = 2
        token = UUID()
        op = operation
        var operands = arguments.dropFirst()
        if op == .remove {
            guard operands.count == 1, let value = UUID(uuidString: operands.first!) else { throw Failure.usage }
            id = value
            operands = []
        } else {
            id = nil
        }
        if (op == .list || op == .status) && operands == ["--json"] { operands = [] }
        if op == .add {
            if operands.first == "--" { operands = operands.dropFirst() }
            else if operands.contains(where: { $0.hasPrefix("-") }) { throw Failure.usage }
        }
        guard !operands.contains("") else { throw Failure.usage }
        paths = operands.map { $0.hasPrefix("/") ? $0 : cwd + "/" + $0 }
        try validate()
    }

    func validate() throws {
        guard v == 2 else { throw Failure.incompatible }
        guard (op == .remove) == (id != nil), (op == .add) == !paths.isEmpty else { throw Failure.usage }
        guard paths.count <= 256, paths.allSatisfy({
            $0.hasPrefix("/") && !$0.utf8.contains(0) && $0.utf8.count < PATH_MAX
        }) else { throw Failure.rejected }
    }
}

package struct Reply: Codable {
    var v = 2
    var token: UUID?
    var busy: Bool?
    var failedIndex: Int?
    package var ids: [UUID] = []
    package var count = 0
    package var running = true
    package var error: Failure?
    package var paths: [String] = []
}

package struct ClipItem: Identifiable, Equatable {
    package let url: URL
    private let device: dev_t
    private let inode: ino_t
    package let id = UUID()
    private let birth: timespec

    static package func == (lhs: ClipItem, rhs: ClipItem) -> Bool { lhs.id == rhs.id }

    func matches(_ other: ClipItem) -> Bool {
        url == other.url && device == other.device && inode == other.inode
            && birth.tv_sec == other.birth.tv_sec && birth.tv_nsec == other.birth.tv_nsec
    }
    package var name: String { url.lastPathComponent }

    init(_ path: String) throws {
        guard let resolved = realpath(path, nil) else {
            throw errno == ENOENT || errno == ENOTDIR ? Failure.missing : Failure.denied
        }
        defer { free(resolved) }
        var info = stat()
        guard let name = String(validatingUTF8: resolved),
              lstat(resolved, &info) == 0 else { throw Failure.denied }
        var volume = statfs()
        guard statfs(resolved, &volume) == 0 else { throw Failure.denied }
        guard volume.f_flags & UInt32(MNT_LOCAL) != 0 else { throw Failure.rejected }
        let kind = info.st_mode & S_IFMT
        guard kind == S_IFREG || kind == S_IFDIR else { throw Failure.rejected }
        guard access(resolved, kind == S_IFDIR ? R_OK | X_OK : R_OK) == 0 else {
            throw Failure.denied
        }
        url = URL(fileURLWithPath: name, isDirectory: kind == S_IFDIR)
        device = info.st_dev
        inode = info.st_ino
        birth = info.st_birthtimespec
    }

    package var available: Bool { (try? matches(ClipItem(url.path))) == true }
}

package struct PathFailure: Error {
    package let failure: Failure
    package let index: Int
}

package enum Change {
    case list, clear, add([ClipItem]), remove(UUID), status, show, hide

    package init(_ request: Request) throws {
        try request.validate()
        switch request.op {
        case .remove: self = .remove(request.id!)
        case .status: self = .status
        case .show: self = .show
        case .hide: self = .hide
        case .list: self = .list
        case .clear: self = .clear
        case .add:
            var seen = Set<URL>()
            var batch: [ClipItem] = []
            for (index, path) in request.paths.enumerated() {
                do {
                    let item = try ClipItem(path)
                    if seen.insert(item.url).inserted { batch.append(item) }
                } catch let failure as Failure {
                    throw PathFailure(failure: failure, index: index)
                }
            }
            guard batch.count <= 20 else { throw Failure.rejected }
            self = .add(batch)
        }
    }
}

package final class Shelf: ObservableObject {
    @Published package private(set) var items: [ClipItem] = []
    package var onVisibility: ((Bool) -> Void)?
    package var onNewItems: (() -> Void)?

    package init() {}
    package func clear() { items = [] }
    package func remove(_ item: ClipItem) { items.removeAll { $0 == item } }

    package func commit(_ change: Change) -> Reply {
        switch change {
        case .status: return Reply(count: items.count)
        case .show: onVisibility?(true)
        case .hide: onVisibility?(false)
        case .remove(let id):
            guard let index = items.firstIndex(where: { $0.id == id }) else { return Reply(error: .missing) }
            items.remove(at: index)
        case .list: return Reply(ids: items.map(\.id), paths: items.map { $0.url.path })
        case .clear: clear()
        case .add(let batch):
            let batch = batch.map { candidate in
                items.first(where: { $0.matches(candidate) }) ?? candidate
            }
            let seen = Set(batch.map(\.url))
            items = Array((batch + items.filter { !seen.contains($0.url) }).prefix(20))
            onNewItems?()
        }
        return Reply()
    }
}
