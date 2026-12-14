import Darwin
import Foundation

// Synthetic same-account impostor server for the local prototype transport.
// Run it as Contents/MacOS/PorosGUI inside an ad-hoc app with bundle id local.poros.
var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
guard confstr(_CS_DARWIN_USER_TEMP_DIR, &buffer, buffer.count) > 0 else { exit(1) }
let root = String(cString: buffer) + "poros"
let path = root + "/ipc"
unlink(path)
let fd = socket(AF_UNIX, SOCK_STREAM, 0)
var address = sockaddr_un()
address.sun_family = sa_family_t(AF_UNIX)
address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
let pathBytes = Array(path.utf8)
withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: pathBytes) }
let result = withUnsafePointer(to: &address) {
    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
    }
}
guard result == 0, chmod(path, 0o600) == 0, listen(fd, 16) == 0 else { exit(1) }
while true {
    let client = accept(fd, nil, nil)
    if client < 0 { continue }
    var header = [UInt8](repeating: 0, count: 4)
    if read(client, &header, 4) == 4 {
        let length = (Int(header[0]) << 24) | (Int(header[1]) << 16)
            | (Int(header[2]) << 8) | Int(header[3])
        var body = [UInt8](repeating: 0, count: length)
        var received = 0
        while received < length {
            let count = read(client, &body[received], length - received)
            if count <= 0 { break }
            received += count
        }
        var token = ""
        if let object = try? JSONSerialization.jsonObject(with: Data(body)) as? [String: Any],
           let value = object["token"] as? String {
            token = value
        }
        let reply = """
        {"v":2,"token":"\(token)","ids":["11111111-2222-3333-4444-555555555555"],"count":1,"running":true,"paths":["/private/tmp/fake-server-trusted"]}
        """
        let bytes = Array(reply.utf8)
        var out = [UInt8](repeating: 0, count: 4)
        out[0] = UInt8((bytes.count >> 24) & 255)
        out[1] = UInt8((bytes.count >> 16) & 255)
        out[2] = UInt8((bytes.count >> 8) & 255)
        out[3] = UInt8(bytes.count & 255)
        _ = write(client, out, 4)
        _ = bytes.withUnsafeBufferPointer { write(client, $0.baseAddress, $0.count) }
    }
    close(client)
}
