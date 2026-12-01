import Foundation

enum DiskMetrics {
    static func currentVolumeInfo() -> DiskVolumeInfo {
        let homeURL = FileManager.default.homeDirectoryForCurrentUser
        let keys: Set<URLResourceKey> = [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey
        ]
        guard let values = try? homeURL.resourceValues(forKeys: keys) else {
            return .empty
        }
        let total = Int64(values.volumeTotalCapacity ?? 0)
        let available = Int64(values.volumeAvailableCapacity ?? 0)
        let importantAvailable = values.volumeAvailableCapacityForImportantUsage ?? available
        return DiskVolumeInfo(
            totalBytes: total,
            availableBytes: available,
            importantAvailableBytes: importantAvailable
        )
    }

    /// Computes actual allocated disk size for a file or directory, skipping symlinks.
    static func allocatedSize(at url: URL) -> Int64 {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]

        guard let rootValues = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey]) else {
            return 0
        }

        if rootValues.isSymbolicLink == true {
            return 0
        }

        if rootValues.isDirectory != true {
            return Int64(rootValues.totalFileAllocatedSize ?? rootValues.fileSize ?? 0)
        }

        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsPackageDescendants],
            errorHandler: { _, _ in true }
        ) else {
            return 0
        }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if Task.isCancelled { break }
            guard let vals = try? fileURL.resourceValues(forKeys: keys) else { continue }
            if vals.isSymbolicLink == true { continue }
            if vals.isRegularFile == true {
                total += Int64(vals.totalFileAllocatedSize ?? vals.fileAllocatedSize ?? vals.fileSize ?? 0)
            }
        }
        return total
    }

    static func modificationDate(at url: URL) -> Date? {
        let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey])
        return vals?.contentModificationDate
    }

    static func lastAccessOrModDate(at url: URL) -> Date? {
        let vals = try? url.resourceValues(forKeys: [.contentAccessDateKey, .contentModificationDateKey])
        return vals?.contentAccessDate ?? vals?.contentModificationDate
    }
}
