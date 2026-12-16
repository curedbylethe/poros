import Darwin
import Foundation

package enum PutSelection: Codable {
    package enum Selector: Codable {
        case position(Int)
        case id(UUID)
    }

    case all
    case items([Selector])

    package init(_ arguments: [String]) throws {
        if arguments == ["--all"] {
            self = .all
            return
        }

        let limit = SpoolPolicy.defaultPolicy.maxShelfEntries
        var selectors: [Selector] = []
        for argument in arguments {
            for field in argument.split(separator: ",", omittingEmptySubsequences: false) {
                if let id = UUID(uuidString: String(field)) {
                    selectors.append(.id(id))
                    continue
                }
                let bounds = field.components(separatedBy: "...")
                guard (1...2).contains(bounds.count),
                      let first = Int(bounds[0]), let last = Int(bounds.last!),
                      bounds.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) } }),
                      first >= 1, first <= last, last <= limit else {
                    throw Failure.usage
                }
                selectors.append(contentsOf: (first...last).map(Selector.position))
            }
        }
        self = .items(selectors)
        try validate()
    }

    func validate() throws {
        guard case .items(let selectors) = self else { return }
        let policy = SpoolPolicy.defaultPolicy
        guard (1...policy.maxOperands).contains(selectors.count),
              selectors.allSatisfy({
                  if case .position(let number) = $0 { return (1...policy.maxShelfEntries).contains(number) }
                  return true
              }) else { throw Failure.usage }
    }

    func resolve(in items: [ClipItem]) throws -> [ClipItem] {
        try validate()
        guard !items.isEmpty else { throw Failure.missing }
        guard case .items(let selectors) = self else { return items }
        let shelfIDs = Set(items.map(\.id))
        var selected = Set<UUID>()
        for selector in selectors {
            switch selector {
            case .position(let number):
                guard number <= items.count else { throw Failure.missing }
                selected.insert(items[number - 1].id)
            case .id(let id):
                guard shelfIDs.contains(id) else { throw Failure.missing }
                selected.insert(id)
            }
        }
        return items.filter { selected.contains($0.id) }
    }
}

package struct PutError: Error {
    package let code: Failure
    package let message: String
    package let name: String?
    package let completed: [String]

    package static func usage(_ message: String) -> Self {
        Self(code: .usage, message: message, name: nil, completed: [])
    }
}

package enum Put {
    package static func copy(
        _ files: [(item: ListedItem, fd: Int32)], to directory: String, asDirectory directoryName: String? = nil
    ) throws -> [String] {
        if let directoryName, !SpoolLayout.isValidFilename(directoryName) { throw Failure.usage }

        var completed: [String] = []
        func error(_ message: String, name: String? = nil, errno value: Int32 = errno) -> PutError {
            let code: Failure
            switch value {
            case ENOENT, ENOTDIR: code = .missing
            case EACCES, EPERM, EROFS: code = .denied
            default: code = .rejected
            }
            let detail = value == EEXIST ? message : "\(message) \(String(cString: strerror(value)))."
            return PutError(code: code, message: detail, name: name, completed: completed)
        }

        let dir = open(directory, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard dir >= 0 else { throw error("Cannot open destination directory.", name: directory) }
        defer { close(dir) }
        var mount = statfs()
        guard fstatfs(dir, &mount) == 0 else {
            throw error("Cannot check destination filesystem.", name: directory)
        }
        guard mount.f_flags & UInt32(MNT_LOCAL) != 0 else {
            throw error("Put requires a local destination directory.", name: directory, errno: EINVAL)
        }

        func checkAvailable(_ name: String) throws {
            var info = stat()
            if fstatat(dir, name, &info, AT_SYMLINK_NOFOLLOW) == 0 {
                throw error("Destination already exists.", name: name, errno: EEXIST)
            }
            guard errno == ENOENT else { throw error("Cannot check destination.", name: name) }
        }

        if let directoryName { try checkAvailable(directoryName) }
        for (item, source) in files {
            var info = stat()
            guard SpoolLayout.isValidFilename(item.name),
                  fcntl(source, F_GETFL) & O_ACCMODE == O_RDONLY,
                  fstat(source, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
                  info.st_size >= 0, UInt64(info.st_size) == item.size else { throw Failure.rejected }
            if directoryName == nil { try checkAvailable(item.name) }
        }

        let temporary = ".poros-put-" + UUID().uuidString
        guard mkdirat(dir, temporary, 0o700) == 0 else {
            throw error("Cannot prepare files in destination directory.", name: directory)
        }
        var publishedDirectory = false
        defer {
            if !publishedDirectory { _ = unlinkat(dir, temporary, AT_REMOVEDIR) }
        }
        let staging = openat(dir, temporary, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard staging >= 0 else { throw error("Cannot open temporary directory.", name: directory) }
        defer { close(staging) }

        // The destination may grant inherited access even when the requested mode is 0700.
        guard let emptyACL = acl_init(0) else { throw error("Cannot prepare private staging.") }
        let clearedACL = acl_set_fd(staging, emptyACL)
        let aclError = errno
        acl_free(UnsafeMutableRawPointer(emptyACL))
        guard clearedACL == 0 || aclError == ENOTSUP || aclError == EOPNOTSUPP else {
            throw error("Cannot clear inherited staging permissions.", name: directory, errno: aclError)
        }

        // Reserving every basename here detects collisions under the destination file system's naming rules.
        var reserved: [Int32] = []
        defer {
            for (file, fd) in zip(files, reserved) {
                close(fd)
                if !publishedDirectory { _ = unlinkat(staging, file.item.name, 0) }
            }
        }
        for (item, _) in files {
            let fd = openat(staging, item.name, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
            guard fd >= 0 else {
                let reason = errno
                let message = reason == EEXIST ? "Selected files have conflicting names." : "Cannot prepare destination file."
                throw error(message, name: item.name, errno: reason)
            }
            reserved.append(fd)
        }

        for ((item, source), destination) in zip(files, reserved) {
            try copySnapshot(source, to: destination, size: item.size) { error($0, name: item.name) }
        }
        if let directoryName {
            guard renameatx_np(dir, temporary, dir, directoryName, UInt32(RENAME_EXCL)) == 0 else {
                let reason = errno
                let message = reason == EEXIST ? "Destination already exists." : "Cannot publish destination directory."
                throw error(message, name: directoryName, errno: reason)
            }
            publishedDirectory = true
            return files.map { $0.item.name }
        }
        for (item, _) in files {
            guard renameatx_np(staging, item.name, dir, item.name, UInt32(RENAME_EXCL)) == 0 else {
                let reason = errno
                let message = reason == EEXIST ? "Destination already exists." : "Cannot publish destination file."
                throw error(message, name: item.name, errno: reason)
            }
            completed.append(item.name)
        }
        return completed
    }

    private static func copySnapshot(
        _ source: Int32, to destination: Int32, size: UInt64, failure: (String) -> PutError
    ) throws {
        guard fcopyfile(source, destination, nil, copyfile_flags_t(COPYFILE_DATA)) == 0 else {
            throw failure("Cannot copy snapshot.")
        }
        var info = stat()
        guard fstat(destination, &info) == 0 else { throw failure("Cannot check copied file.") }
        guard info.st_size >= 0, UInt64(info.st_size) == size else { throw Failure.rejected }

        let name = SpoolPolicy.quarantineXattr
        let length = fgetxattr(source, name, nil, 0, 0, 0)
        if length < 0 {
            guard errno == ENOATTR else { throw failure("Cannot read snapshot quarantine.") }
            return
        }
        var quarantine = Data(count: length)
        try quarantine.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in
            guard fgetxattr(source, name, buffer.baseAddress, length, 0, 0) == length else {
                throw failure("Cannot read snapshot quarantine.")
            }
            guard fsetxattr(destination, name, buffer.baseAddress, length, 0, 0) == 0 else {
                throw failure("Cannot preserve snapshot quarantine.")
            }
        }
    }
}
