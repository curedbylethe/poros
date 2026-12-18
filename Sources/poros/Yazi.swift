import Foundation

struct YaziIntegration {
    private let files = FileManager.default
    private let environment = ProcessInfo.processInfo.environment
    private let resources: URL

    init(app: URL) {
        resources = app.appendingPathComponent("Contents/Resources")
    }

    private var config: URL {
        if let path = environment["YAZI_CONFIG_HOME"], path.hasPrefix("/") {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        let home = environment["HOME"].flatMap { $0.hasPrefix("/") ? $0 : nil }
            ?? files.homeDirectoryForCurrentUser.path
        let base = environment["XDG_CONFIG_HOME"].flatMap { $0.hasPrefix("/") ? $0 : nil }
            ?? URL(fileURLWithPath: home, isDirectory: true).appendingPathComponent(".config").path
        return URL(fileURLWithPath: base, isDirectory: true).appendingPathComponent("yazi")
    }

    private var bundledPlugin: URL { resources.appendingPathComponent("poros.yazi") }
    private var plugin: URL { config.appendingPathComponent("plugins/poros.yazi") }
    private var keymap: URL { config.appendingPathComponent("keymap.toml") }

    func install() throws -> Bool {
        let snippet = try String(contentsOf: resources.appendingPathComponent("keymap-snippet.toml"), encoding: .utf8)
        let parent = plugin.deletingLastPathComponent()
        try files.createDirectory(at: parent, withIntermediateDirectories: true)
        let staging = parent.appendingPathComponent(".poros-\(UUID().uuidString)")
        try files.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: staging) }
        let copy = staging.appendingPathComponent("poros.yazi")
        try files.copyItem(at: bundledPlugin, to: copy)

        if renamex_np(copy.path, plugin.path, UInt32(RENAME_EXCL)) == 0 {
            print("Installed plugin at \(plugin.path.debugDescription).")
        } else {
            guard errno == EEXIST else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            guard pluginMatches else {
                print("Plugin conflict at \(plugin.path.debugDescription). Move the existing plugin aside before retrying.")
                return false
            }
            print("Bundled plugin already installed at \(plugin.path.debugDescription).")
        }
        print("Merge the Yank and Put bindings into \(keymap.path.debugDescription). Show, Hide, and Clear are optional.")
        print("If prepend_keymap is already an inline array, add the entries to that array.")
        print("\n" + snippet, terminator: "")
        return true
    }

    private var pluginMatches: Bool {
        let bundled = bundledPlugin.appendingPathComponent("main.lua")
        let installed = plugin.appendingPathComponent("main.lua")
        return files.fileExists(atPath: bundled.path) && files.contentsEqual(atPath: bundled.path, andPath: installed.path)
    }

    private func executable(_ name: String) -> URL? {
        environment["PATH"]?.split(separator: ":", omittingEmptySubsequences: false)
            .map { URL(fileURLWithPath: $0.isEmpty ? "." : String($0), isDirectory: true).appendingPathComponent(name) }
            .first { url in
                var directory: ObjCBool = false
                return files.fileExists(atPath: url.path, isDirectory: &directory)
                    && !directory.boolValue && files.isExecutableFile(atPath: url.path)
            }
    }

    private func version(_ yazi: URL) throws -> String? {
        let process = Process()
        let output = Pipe()
        process.executableURL = yazi
        process.arguments = ["--version"]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }
        try process.run()
        let reader = output.fileHandleForReading
        // The supported Yazi prints a short version report and exits.
        guard done.wait(timeout: .now() + 3) == .success else {
            kill(process.processIdentifier, SIGKILL)
            return nil
        }
        guard process.terminationStatus == 0 else { return nil }
        let fd = reader.fileDescriptor
        guard fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: 4096)
        let count = read(fd, &bytes, bytes.count)
        guard count > 0 else { return nil }
        let report = String(decoding: bytes.prefix(count), as: UTF8.self)
        let pattern = #"(?m)^[ \t]*(?:Version:[ \t]*|[Yy]azi[ \t]+)\d+\.\d+\.\d+(?=\s|$)"#
        guard let range = report.range(of: pattern, options: .regularExpression) else { return nil }
        return report[range].split(whereSeparator: \.isWhitespace).last.map(String.init)
    }

    func doctor() -> Bool {
        var healthy = true
        func report(_ ok: Bool, _ topic: String, _ detail: String) {
            healthy = healthy && ok
            print("\(ok ? "OK" : "CHECK") \(topic): \(detail)")
        }

        print("Yazi configuration: \(config.path.debugDescription)")
        if pluginMatches {
            report(true, "Plugin", "matches bundled adapter.")
        } else {
            var info = stat()
            let missing = lstat(plugin.path, &info) == -1 && errno == ENOENT
            report(false, "Plugin", missing
                   ? "missing. Run poros integration install yazi."
                   : "cannot verify the installed adapter against the bundle. Inspect \(plugin.path.debugDescription).")
        }

        if let poros = executable("poros") {
            let expected = resources.deletingLastPathComponent().appendingPathComponent("MacOS/poros-cli")
            let matches = poros.resolvingSymlinksInPath().path == expected.path
            report(matches, "Poros PATH", matches ? poros.path.debugDescription
                   : "\(poros.path.debugDescription) shadows this Poros installation.")
        } else {
            report(false, "Poros PATH", "poros is missing from this PATH. Run doctor from the shell that launches Yazi.")
        }

        if let yazi = executable("yazi") {
            let tested = "26.9.1"
            let found = try? version(yazi)
            report(found == tested, "Yazi version", found == tested
                   ? "\(tested) at \(yazi.path.debugDescription)."
                   : "\(found ?? "unknown") at \(yazi.path.debugDescription). Tested version is \(tested).")
        } else {
            report(false, "Yazi version", "yazi is missing from this PATH.")
        }

        do {
            let source = try String(contentsOf: keymap, encoding: .utf8)
            let issues = YaziKeymap.issues(in: source)
            if issues.isEmpty { report(true, "Keymap", "found Yank and Put bindings.") }
            for issue in issues { report(false, "Keymap", issue) }
        } catch {
            report(false, "Keymap", "cannot read \(keymap.path.debugDescription). Merge the bindings printed by install.")
        }
        return healthy
    }
}

private enum YaziKeymap {
    private struct Binding {
        let keys: [String]
        let commands: [String]
        let layer: String
    }

    private static let quoted = #""(?:[^"\\\n]|\\.)*"|'[^'\n]*'"#

    static func issues(in source: String) -> [String] {
        // shortcut: scan common Yazi keymap layouts; use a TOML parser if full syntax validation is needed.
        let token = #"(?s)""".*?"""|'''.*?'''|("# + quoted + #")|#[^\n]*"#
        var text = ""
        var start = source.startIndex
        for match in matches(token, in: source) {
            text += source[start..<match.range.lowerBound]
            if !match[0].hasPrefix("#") {
                text += match[0].contains("\n") ? "\"\"" : match[0]
            }
            start = match.range.upperBound
        }
        text += source[start...]
        let headers = matches(#"(?m)^[ \t]*\[\[?[ \t]*([\w. \t]+?)[ \t]*\]\]?[ \t]*$"#, in: text)
        var bindings: [Binding] = []
        var replacesDefaults = false
        for (index, header) in headers.enumerated() {
            let end = index + 1 < headers.count ? headers[index + 1].range.lowerBound : text.endIndex
            let body = String(text[header.range.upperBound..<end])
            let name = header[1].filter { !$0.isWhitespace }
            let layers = ["prepend_keymap", "append_keymap", "keymap"]
            if name == "mgr" {
                let arrays = matches(#"(?m)^[ \t]*(prepend_keymap|append_keymap|keymap)\s*=\s*\["#, in: body)
                for (offset, array) in arrays.enumerated() {
                    let end = offset + 1 < arrays.count ? arrays[offset + 1].range.lowerBound : body.endIndex
                    let contents = String(body[array.range.upperBound..<end])
                    replacesDefaults = replacesDefaults || array[1] == "keymap"
                    for table in matches(#"\{((?:"# + quoted + #"|[^{}"'])*)\}"#, in: contents) {
                        if let binding = binding(in: table[1], layer: array[1]) { bindings.append(binding) }
                    }
                }
            } else if let layer = layers.first(where: { name == "mgr." + $0 }) {
                replacesDefaults = replacesDefaults || layer == "keymap"
                if let binding = binding(in: body, layer: layer) { bindings.append(binding) }
            }
        }

        return [("Yank", "y", "add"), ("Put", "p", "put")].flatMap { label, key, action -> [String] in
            let command = "plugin poros " + action
            let defined = bindings.filter { $0.commands.contains(command) }
            let sequences = defined.isEmpty ? [[";", key]] : defined.map(\.keys)
            var issues = defined.isEmpty ? ["Missing Poros \(label) binding (suggested ; \(key))."] : []
            for keys in sequences {
                let sequence = keys.joined(separator: " ")
                if bindings.contains(where: {
                    !$0.commands.contains(command) && ($0.keys.starts(with: keys) || keys.starts(with: $0.keys))
                }) {
                    issues.append("Poros \(label) key conflict for \(sequence.debugDescription). Choose a different sequence or remove the overlapping binding.")
                }
                if !replacesDefaults, !defined.isEmpty,
                   defined.filter({ $0.keys == keys }).allSatisfy({ $0.layer == "append_keymap" }) {
                    issues.append("Yazi defaults can shadow Poros \(label) in append_keymap. Use prepend_keymap to give it priority.")
                }
            }
            return issues
        }
    }

    private static func binding(in text: String, layer: String) -> Binding? {
        func values(_ name: String) -> [String] {
            let string = "(?:" + quoted + ")"
            let pattern = #"(?:^|\n|,)\s*"# + name + #"\s*=\s*("# + string + #"|\[(?:\s|,|"# + string + #")*\])|"# + string
            guard let field = matches(pattern, in: text).first(where: { !$0[1].isEmpty }) else { return [] }
            return matches(quoted, in: field[1]).compactMap {
                if $0[0].hasPrefix("'") { return String($0[0].dropFirst().dropLast()) }
                return try? JSONDecoder().decode(String.self, from: Data($0[0].utf8))
            }
        }
        let keys = values("on")
        let platform = values("for").first
        guard !keys.isEmpty, platform == nil || platform == "macos" || platform == "unix" else { return nil }
        let commands = values("run").map { command in
            let words = command.split(whereSeparator: \.isWhitespace)
            if words.count == 4, words.prefix(3) == ["plugin", "poros", "--"] {
                return "plugin poros " + words[3]
            }
            return words.joined(separator: " ")
        }
        return Binding(keys: keys, commands: commands, layer: layer)
    }

    private struct Match {
        let range: Range<String.Index>
        let groups: [String]
        subscript(_ index: Int) -> String { groups[index] }
    }

    private static func matches(_ pattern: String, in text: String) -> [Match] {
        let regex = try! NSRegularExpression(pattern: pattern)
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            let groups = (0..<match.numberOfRanges).map { index in
                Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
            }
            return Match(range: range, groups: groups)
        }
    }
}
