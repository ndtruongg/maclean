import CoreServices
import Foundation

enum SpotlightHelper {
    /// Returns the last-used date from Spotlight metadata (`kMDItemLastUsedDate`),
    /// falling back to file access/modification date if unavailable.
    static func lastUsedDate(for url: URL) -> Date? {
        if let mdItem = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL),
           let raw = MDItemCopyAttribute(mdItem, kMDItemLastUsedDate) as? Date {
            return raw
        }
        return DiskMetrics.lastAccessOrModDate(at: url)
    }

    static func daysSince(_ date: Date?) -> Int? {
        guard let date else { return nil }
        return Calendar.current.dateComponents([.day], from: date, to: Date()).day
    }
}
