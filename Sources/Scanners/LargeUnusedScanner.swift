import Foundation

struct LargeUnusedScanner {
    static func scan(
        minSizeMB: Int,
        customExclusions: [String],
        onProgress: @Sendable (String) -> Void
    ) async -> [LargeFileItem] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let minBytes = Int64(minSizeMB) * 1024 * 1024

        let targetFolders = ["Downloads", "Desktop", "Documents", "Movies", "Pictures", "Music"]
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileSizeKey
        ]

        var results: [LargeFileItem] = []

        for folderName in targetFolders {
            if Task.isCancelled { return results }
            let dirURL = home.appendingPathComponent(folderName)
            guard fm.fileExists(atPath: dirURL.path) else { continue }
            onProgress("Đang quét file nặng trong ~/\(folderName)...")
            let folderItems = scanFolderSync(dirURL: dirURL, minBytes: minBytes, keys: keys, customExclusions: customExclusions)
            results.append(contentsOf: folderItems)
        }

        return results.sorted { $0.sizeBytes > $1.sizeBytes }
    }

    private static func scanFolderSync(
        dirURL: URL,
        minBytes: Int64,
        keys: Set<URLResourceKey>,
        customExclusions: [String]
    ) -> [LargeFileItem] {
        var found: [LargeFileItem] = []
        guard let enumerator = FileManager.default.enumerator(
            at: dirURL,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { _, _ in true }
        ) else { return found }

        for case let fileURL as URL in enumerator {
            if Task.isCancelled { return found }
            guard let vals = try? fileURL.resourceValues(forKeys: keys) else { continue }
            guard vals.isRegularFile == true, vals.isSymbolicLink != true else { continue }

            let size = Int64(vals.totalFileAllocatedSize ?? vals.fileSize ?? 0)
            guard size >= minBytes else { continue }

            let path = fileURL.path
            if SafetyGuard.isProtected(path: path, customExclusions: customExclusions) { continue }

            let lastUsed = SpotlightHelper.lastUsedDate(for: fileURL)
            let kind = LargeFileKind.classify(extension: fileURL.pathExtension)

            found.append(
                LargeFileItem(
                    name: fileURL.lastPathComponent,
                    path: path,
                    sizeBytes: size,
                    kind: kind,
                    lastUsedDate: lastUsed,
                    isSelected: false
                )
            )
        }
        return found
    }
}
