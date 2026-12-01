import Foundation

struct SpaceLensScanner {
    static func scanDirectory(
        at path: String,
        customExclusions: [String],
        onProgress: @Sendable (String) -> Void
    ) async -> [SpaceNode] {
        let fm = FileManager.default
        let rootURL = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL

        guard let entries = try? fm.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: []
        ) else {
            return []
        }

        let validEntries = entries.filter { entry in
            let name = entry.lastPathComponent
            if name == ".DS_Store" || name == ".Trash" { return false }
            let vals = try? entry.resourceValues(forKeys: [.isSymbolicLinkKey])
            return vals?.isSymbolicLink != true
        }

        onProgress("Đang đo dung lượng \(validEntries.count) mục trong \(rootURL.lastPathComponent)...")

        var nodes: [SpaceNode] = []
        nodes.reserveCapacity(validEntries.count)

        await withTaskGroup(of: SpaceNode?.self) { group in
            for entry in validEntries {
                group.addTask {
                    if Task.isCancelled { return nil }
                    let vals = try? entry.resourceValues(forKeys: [.isDirectoryKey])
                    let isDir = vals?.isDirectory == true
                    let size = DiskMetrics.allocatedSize(at: entry)
                    guard size > 0 else { return nil }
                    let isProtected = SafetyGuard.isProtected(path: entry.path, customExclusions: customExclusions)
                    return SpaceNode(
                        name: entry.lastPathComponent,
                        path: entry.path,
                        sizeBytes: size,
                        isDirectory: isDir,
                        isProtected: isProtected
                    )
                }
            }

            for await node in group {
                if let node {
                    nodes.append(node)
                }
            }
        }

        return nodes.sorted { $0.sizeBytes > $1.sizeBytes }
    }
}
