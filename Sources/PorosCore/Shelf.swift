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
        case .rejected: return "Invalid request, unsupported file type or size limit exceeded."
        case .unknown: return "Reply lost or invalid. Check poros list before retrying."
        }
    }
}

package enum Operation: String, Codable { case add, list, clear }

package struct Request: Codable {
    let v: Int
    package let op: Operation
    let paths: [String]

    package init(_ arguments: [String], cwd: String = FileManager.default.currentDirectoryPath) throws {
        guard let first = arguments.first, let operation = Operation(rawValue: first) else {
            throw Failure.usage
        }
        v = 1
        op = operation
        var operands = arguments.dropFirst()
        if op == .add {
            if operands.first == "--" { operands = operands.dropFirst() }
            else if operands.contains(where: { $0.hasPrefix("-") }) { throw Failure.usage }
        }
        guard !operands.contains("") else { throw Failure.usage }
        paths = operands.map { $0.hasPrefix("/") ? $0 : cwd + "/" + $0 }
        try validate()
    }

    func validate() throws {
        guard v == 1 else { throw Failure.incompatible }
        guard (op == .add) == !paths.isEmpty else { throw Failure.usage }
        guard paths.count <= 256, paths.allSatisfy({
            $0.hasPrefix("/") && !$0.utf8.contains(0) && $0.utf8.count < PATH_MAX
        }) else { throw Failure.rejected }
    }
}

package struct Reply: Codable {
    var v = 1
    package var error: Failure?
    package var paths: [String] = []
}

package struct ClipItem: Identifiable, Equatable {
    package let url: URL
    private let device: dev_t
    private let inode: ino_t
    package var id: URL { url }
    package var name: String { url.lastPathComponent }

    init(_ path: String) throws {
        guard let resolved = realpath(path, nil) else {
            throw errno == ENOENT || errno == ENOTDIR ? Failure.missing : Failure.denied
        }
        defer { free(resolved) }
        var info = stat()
        guard let name = String(validatingUTF8: resolved),
              lstat(resolved, &info) == 0 else { throw Failure.denied }
        let kind = info.st_mode & S_IFMT
        guard kind == S_IFREG || kind == S_IFDIR else { throw Failure.rejected }
        guard access(resolved, kind == S_IFDIR ? R_OK | X_OK : R_OK) == 0 else {
            throw Failure.denied
        }
        url = URL(fileURLWithPath: name, isDirectory: kind == S_IFDIR)
        device = info.st_dev
        inode = info.st_ino
    }

    package var available: Bool { (try? ClipItem(url.path)) == self }
}

package enum Change {
    case list, clear, add([ClipItem])

    package init(_ request: Request) throws {
        try request.validate()
        switch request.op {
        case .list: self = .list
        case .clear: self = .clear
        case .add:
            var seen = Set<URL>()
            let batch = try request.paths.map(ClipItem.init).filter { seen.insert($0.id).inserted }
            guard batch.count <= 20 else { throw Failure.rejected }
            self = .add(batch)
        }
    }
}

package final class Shelf: ObservableObject {
    @Published package private(set) var items: [ClipItem] = []
    package var onNewItems: (() -> Void)?

    package init() {}
    package func clear() { items = [] }
    package func remove(_ item: ClipItem) { items.removeAll { $0 == item } }

    package func commit(_ change: Change) -> Reply {
        switch change {
        case .list: return Reply(paths: items.map { $0.url.path })
        case .clear: clear()
        case .add(let batch):
            let seen = Set(batch.map(\.id))
            items = Array((batch + items.filter { !seen.contains($0.id) }).prefix(20))
            onNewItems?()
        }
        return Reply()
    }
}
