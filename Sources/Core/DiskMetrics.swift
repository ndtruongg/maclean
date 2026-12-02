import Darwin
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

    /// Ultra-fast allocated disk size using POSIX `fts_open` (no URL object allocation per file).
    /// Reads actual APFS allocated blocks (`st_blocks * 512`), skipping symlinks.
    static func allocatedSize(at url: URL) -> Int64 {
        allocatedSize(atPath: url.path)
    }

    static func allocatedSize(atPath path: String) -> Int64 {
        var st = stat()
        guard lstat(path, &st) == 0 else { return 0 }
        let mode = st.st_mode & S_IFMT
        if mode == S_IFLNK { return 0 }
        if mode != S_IFDIR {
            return Int64(st.st_blocks) * 512
        }

        return path.withCString { cPath -> Int64 in
            var paths: [UnsafeMutablePointer<CChar>?] = [strdup(cPath), nil]
            defer {
                if let p = paths[0] { free(p) }
            }
            guard let tree = fts_open(&paths, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else {
                return 0
            }
            defer { fts_close(tree) }

            var total: Int64 = 0
            var counter = 0
            while let entry = fts_read(tree) {
                counter &+= 1
                if (counter & 4095) == 0 && Task.isCancelled {
                    break
                }
                let info = Int32(entry.pointee.fts_info)
                if info == FTS_F {
                    if let statp = entry.pointee.fts_statp {
                        total += Int64(statp.pointee.st_blocks) * 512
                    }
                }
            }
            return total
        }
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
