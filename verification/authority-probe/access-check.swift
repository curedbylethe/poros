import Darwin
import Foundation

for path in CommandLine.arguments.dropFirst() {
    var info = stat()
    let statResult = lstat(path, &info)
    let accessResult = access(path, R_OK)
    let accessErrno = errno
    let fd = open(path, O_RDONLY | O_CLOEXEC)
    if fd >= 0 {
        var buffer = [UInt8](repeating: 0, count: 64)
        let count = read(fd, &buffer, buffer.count)
        print("path=\(path) lstat=\(statResult) access=\(accessResult) accessErrno=\(accessErrno) open=ok read=\(count)")
        close(fd)
    } else {
        let openErrno = errno
        print("path=\(path) lstat=\(statResult) access=\(accessResult) accessErrno=\(accessErrno) open=error openErrno=\(openErrno)")
    }
}
