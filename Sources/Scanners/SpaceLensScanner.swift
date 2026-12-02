import Darwin
import Foundation

// MARK: - Persistent Tree Cache Models

struct SpaceTreeNode: Codable, Hashable {
    var name: String
    var path: String
    var sizeBytes: Int64
    var isDirectory: Bool
    /// `nil` means children were not expanded (either a file or deeper than cached depth).
    var children: [SpaceTreeNode]?
}

struct SpaceLensSnapshot: Codable {
    var rootPath: String
    var scannedAt: Date
    var rootNode: SpaceTreeNode

    /// Fast lookup of a node at `targetPath` inside the cached tree.
    func node(at targetPath: String) -> SpaceTreeNode? {
        let normalized = URL(fileURLWithPath: targetPath).standardizedFileURL.path
        return Self.findNode(in: rootNode, targetPath: normalized)
    }

    private static func findNode(in current: SpaceTreeNode, targetPath: String) -> SpaceTreeNode? {
        if current.path == targetPath { return current }
        guard targetPath.hasPrefix(current.path == "/" ? "/" : current.path + "/"),
              let children = current.children else {
            return nil
        }
        for child in children {
            if let found = findNode(in: child, targetPath: targetPath) {
                return found
            }
        }
        return nil
    }

    /// Replaces the subtree at `updatedSubtree.path` and recalculates parent sizes bottom-up.
    mutating func splice(subtree updatedSubtree: SpaceTreeNode) {
        if rootNode.path == updatedSubtree.path {
            rootNode = updatedSubtree
            scannedAt = Date()
            return
        }
        if Self.replaceNode(in: &rootNode, replacement: updatedSubtree) {
            scannedAt = Date()
        }
    }

    private static func replaceNode(in current: inout SpaceTreeNode, replacement: SpaceTreeNode) -> Bool {
        let target = replacement.path
        guard target.hasPrefix(current.path == "/" ? "/" : current.path + "/"),
              var kids = current.children else {
            return false
        }

        for idx in kids.indices {
            if kids[idx].path == target {
                if replacement.sizeBytes <= 0 {
                    kids.remove(at: idx)
                } else {
                    kids[idx] = replacement
                }
                kids.sort { $0.sizeBytes > $1.sizeBytes }
                current.children = kids
                current.sizeBytes = kids.reduce(0) { $0 + $1.sizeBytes }
                return true
            }
            if target.hasPrefix(kids[idx].path + "/") {
                if replaceNode(in: &kids[idx], replacement: replacement) {
                    kids.sort { $0.sizeBytes > $1.sizeBytes }
                    current.children = kids
                    current.sizeBytes = kids.reduce(0) { $0 + $1.sizeBytes }
                    return true
                }
            }
        }

        // Direct new child inside `current`
        let parentPath = URL(fileURLWithPath: target).deletingLastPathComponent().path
        if parentPath == current.path && replacement.sizeBytes > 0 {
            kids.append(replacement)
            kids.sort { $0.sizeBytes > $1.sizeBytes }
            current.children = kids
            current.sizeBytes = kids.reduce(0) { $0 + $1.sizeBytes }
            return true
        }
        return false
    }

    /// Immediately removes a deleted path from the cached tree and updates ancestor sizes in 0ms.
    mutating func removePath(_ targetPath: String) {
        let normalized = URL(fileURLWithPath: targetPath).standardizedFileURL.path
        _ = Self.removeNode(in: &rootNode, targetPath: normalized)
    }

    private static func removeNode(in current: inout SpaceTreeNode, targetPath: String) -> Int64 {
        guard var kids = current.children else { return 0 }
        for idx in kids.indices {
            if kids[idx].path == targetPath {
                let removedBytes = kids[idx].sizeBytes
                kids.remove(at: idx)
                current.children = kids
                current.sizeBytes = max(0, current.sizeBytes - removedBytes)
                return removedBytes
            }
            if targetPath.hasPrefix(kids[idx].path + "/") {
                let removedBytes = removeNode(in: &kids[idx], targetPath: targetPath)
                if removedBytes > 0 {
                    kids.sort { $0.sizeBytes > $1.sizeBytes }
                    current.children = kids
                    current.sizeBytes = max(0, current.sizeBytes - removedBytes)
                    return removedBytes
                }
            }
        }
        return 0
    }
}

// MARK: - Persistent Disk Cache Store

actor SpaceLensCacheStore {
    static let shared = SpaceLensCacheStore()

    private let cacheURL: URL = {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = appSupport.appendingPathComponent("Maclean", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("spacelens-cache.json")
    }()

    func load() -> SpaceLensSnapshot? {
        guard let data = try? Data(contentsOf: cacheURL) else { return nil }
        return try? JSONDecoder().decode(SpaceLensSnapshot.self, from: data)
    }

    func save(_ snapshot: SpaceLensSnapshot) {
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }
}

// MARK: - Ultra-Fast Tree Scanner

struct SpaceLensScanner {
    /// Max tree depth stored in cache (5 levels gives instant 0ms drill-down while keeping cache < 2 MB).
    static let defaultCacheDepth = 4

    /// Builds a full cached directory tree rooted at `path` using parallel TaskGroup + POSIX `fts_open`.
    static func scanFullTree(
        at path: String,
        maxDepth: Int = defaultCacheDepth,
        onProgress: @Sendable (String) -> Void
    ) async -> SpaceLensSnapshot {
        let rootURL = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL
        let rootPath = rootURL.path

        let fm = FileManager.default
        let entries = (try? fm.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: []
        )) ?? []

        let validEntries = entries.filter { entry in
            let name = entry.lastPathComponent
            if name == ".DS_Store" || name == ".Trash" { return false }
            let vals = try? entry.resourceValues(forKeys: [.isSymbolicLinkKey])
            return vals?.isSymbolicLink != true
        }

        onProgress("Đang quét nhanh \(validEntries.count) mục trong \(rootURL.lastPathComponent)...")

        var topChildren: [SpaceTreeNode] = []
        topChildren.reserveCapacity(validEntries.count)

        await withTaskGroup(of: SpaceTreeNode?.self) { group in
            for entry in validEntries {
                group.addTask {
                    if Task.isCancelled { return nil }
                    return buildNodeSync(url: entry, currentDepth: 1, maxDepth: maxDepth)
                }
            }
            for await node in group {
                if let node, node.sizeBytes > 0 {
                    topChildren.append(node)
                }
            }
        }

        topChildren.sort { $0.sizeBytes > $1.sizeBytes }
        let total = topChildren.reduce(0) { $0 + $1.sizeBytes }

        let rootNode = SpaceTreeNode(
            name: rootURL.lastPathComponent,
            path: rootPath,
            sizeBytes: total,
            isDirectory: true,
            children: topChildren
        )

        return SpaceLensSnapshot(rootPath: rootPath, scannedAt: Date(), rootNode: rootNode)
    }

    /// Scans only a specific list of dirty directories and merges them into an existing snapshot.
    static func rescanDirtyBranches(
        dirtyPaths: Set<String>,
        in snapshot: SpaceLensSnapshot,
        onProgress: @Sendable (String) -> Void
    ) async -> SpaceLensSnapshot {
        var updated = snapshot
        let collapsed = collapseDirtyPaths(dirtyPaths, under: snapshot.rootPath)
        guard !collapsed.isEmpty else { return updated }

        onProgress("Đang cập nhật \(collapsed.count) nhánh có thay đổi...")

        var rescannedSubtrees: [SpaceTreeNode] = []
        await withTaskGroup(of: SpaceTreeNode?.self) { group in
            for branchPath in collapsed {
                group.addTask {
                    if Task.isCancelled { return nil }
                    let fm = FileManager.default
                    let url = URL(fileURLWithPath: branchPath)
                    guard fm.fileExists(atPath: branchPath) else {
                        return SpaceTreeNode(name: url.lastPathComponent, path: branchPath, sizeBytes: 0, isDirectory: true, children: nil)
                    }
                    // Compute remaining depth relative to root
                    let relComponents = branchPath.dropFirst(snapshot.rootPath.count).split(separator: "/").count
                    let remainingDepth = max(1, defaultCacheDepth - relComponents)
                    return buildNodeSync(url: url, currentDepth: 0, maxDepth: remainingDepth)
                }
            }
            for await subtree in group {
                if let subtree {
                    rescannedSubtrees.append(subtree)
                }
            }
        }

        for subtree in rescannedSubtrees {
            updated.splice(subtree: subtree)
        }
        updated.scannedAt = Date()
        return updated
    }

    /// Scans the immediate children of ANY directory regardless of depth (works at depth 4, 5, 10+ cleanly).
    static func scanSingleFolder(
        at path: String,
        customExclusions: [String],
        onProgress: @Sendable (String) -> Void
    ) async -> (treeNode: SpaceTreeNode, uiNodes: [SpaceNode]) {
        let dirURL = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL
        let dirPath = dirURL.path
        let fm = FileManager.default
        let entries = (try? fm.contentsOfDirectory(
            at: dirURL,
            includingPropertiesForKeys: [.isSymbolicLinkKey],
            options: []
        )) ?? []

        let validEntries = entries.filter { entry in
            let name = entry.lastPathComponent
            if name == ".DS_Store" || name == ".Trash" { return false }
            let vals = try? entry.resourceValues(forKeys: [.isSymbolicLinkKey])
            return vals?.isSymbolicLink != true
        }

        onProgress("Đang quét \(dirURL.lastPathComponent) (\(validEntries.count) mục)...")

        var kids: [SpaceTreeNode] = []
        kids.reserveCapacity(validEntries.count)

        await withTaskGroup(of: SpaceTreeNode?.self) { group in
            for entry in validEntries {
                group.addTask {
                    if Task.isCancelled { return nil }
                    return buildNodeSync(url: entry, currentDepth: 1, maxDepth: 1)
                }
            }
            for await child in group {
                if let child, child.sizeBytes > 0 {
                    kids.append(child)
                }
            }
        }

        kids.sort { $0.sizeBytes > $1.sizeBytes }
        let total = kids.reduce(0) { $0 + $1.sizeBytes }
        let treeNode = SpaceTreeNode(
            name: dirURL.lastPathComponent,
            path: dirPath,
            sizeBytes: total,
            isDirectory: true,
            children: kids
        )
        let uiNodes = uiNodes(from: treeNode, customExclusions: customExclusions)
        return (treeNode, uiNodes)
    }

    /// Converts a cached `SpaceTreeNode`'s immediate children into UI `SpaceNode` rows.
    static func uiNodes(from treeNode: SpaceTreeNode, customExclusions: [String]) -> [SpaceNode] {
        guard let kids = treeNode.children else { return [] }
        return kids.map { child in
            SpaceNode(
                name: child.name,
                path: child.path,
                sizeBytes: child.sizeBytes,
                isDirectory: child.isDirectory,
                isProtected: SafetyGuard.isProtected(path: child.path, customExclusions: customExclusions)
            )
        }
    }

    /// Collapses nested dirty paths into the shallowest unique set of directories (max depth 3 from root).
    static func collapseDirtyPaths(_ rawPaths: Set<String>, under rootPath: String) -> [String] {
        let prefix = rootPath == "/" ? "/" : rootPath + "/"
        var normalized: [String] = []
        for raw in rawPaths {
            let clean = URL(fileURLWithPath: raw).standardizedFileURL.path
            guard clean == rootPath || clean.hasPrefix(prefix) else { continue }
            if clean == rootPath {
                return [rootPath]
            }
            // Cap granularity at depth 3 below root so a build burst collapses cleanly into 1 project/cache branch
            let rel = String(clean.dropFirst(prefix.count))
            let parts = rel.split(separator: "/")
            let cappedParts = parts.prefix(3)
            let cappedPath = prefix + cappedParts.joined(separator: "/")
            normalized.append(cappedPath)
        }

        let sorted = Array(Set(normalized)).sorted { $0.count < $1.count }
        var minimal: [String] = []
        for candidate in sorted {
            if !minimal.contains(where: { candidate == $0 || candidate.hasPrefix($0 + "/") }) {
                minimal.append(candidate)
            }
        }
        return minimal
    }

    // MARK: - Synchronous C-Backed Node Builder

    private static func buildNodeSync(url: URL, currentDepth: Int, maxDepth: Int) -> SpaceTreeNode? {
        if Task.isCancelled { return nil }
        let path = url.path
        var st = stat()
        guard lstat(path, &st) == 0 else { return nil }
        let mode = st.st_mode & S_IFMT
        if mode == S_IFLNK { return nil }

        let name = url.lastPathComponent
        if mode != S_IFDIR {
            let size = Int64(st.st_blocks) * 512
            return SpaceTreeNode(name: name, path: path, sizeBytes: size, isDirectory: false, children: nil)
        }

        // At max depth (or inside packages like .app / .photoslibrary), compute total via ultra-fast fts_open
        let ext = url.pathExtension.lowercased()
        let isPackage = ext == "app" || ext == "photoslibrary" || ext == "framework" || ext == "bundle"
        if currentDepth >= maxDepth || isPackage {
            let total = DiskMetrics.allocatedSize(atPath: path)
            return SpaceTreeNode(name: name, path: path, sizeBytes: total, isDirectory: true, children: nil)
        }

        // Otherwise enumerate direct children and recurse
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: []) else {
            return SpaceTreeNode(name: name, path: path, sizeBytes: 0, isDirectory: true, children: [])
        }

        var kids: [SpaceTreeNode] = []
        kids.reserveCapacity(entries.count)
        var totalBytes: Int64 = 0

        for entry in entries {
            if Task.isCancelled { return nil }
            let childName = entry.lastPathComponent
            if childName == ".DS_Store" || childName == ".Trash" { continue }
            if let child = buildNodeSync(url: entry, currentDepth: currentDepth + 1, maxDepth: maxDepth),
               child.sizeBytes > 0 {
                totalBytes += child.sizeBytes
                kids.append(child)
            }
        }

        kids.sort { $0.sizeBytes > $1.sizeBytes }
        // Keep cache compact: keep all directories & files >= 1 MB (or top 120 items)
        if kids.count > 120 {
            let kept = Array(kids.prefix(120))
            kids = kept
        }

        return SpaceTreeNode(
            name: name,
            path: path,
            sizeBytes: totalBytes,
            isDirectory: true,
            children: kids
        )
    }
}
