import Foundation

package enum PorosFormat {
    private static let locale = Locale(identifier: "en_US_POSIX")

    package static func count(_ value: Int) -> String {
        String(format: "%02d", value)
    }

    package static func megabytes(_ bytes: UInt64) -> String {
        String(format: "%.1f", locale: locale, Double(bytes) / 1_000_000)
    }

    package static func totalMegabytes(_ items: [ClipItem]) -> String {
        let bytes = items.reduce(UInt64(0)) { $0 &+ $1.size }
        return megabytes(bytes)
    }

    package static func fileMeta(_ item: ClipItem) -> String {
        fileMeta(url: item.url, size: item.size)
    }

    package static func fileMeta(url: URL, size: UInt64) -> String {
        let ext = url.pathExtension.uppercased()
        return "\(ext.isEmpty ? "FILE" : ext) / \(megabytes(size)) MB"
    }
}
