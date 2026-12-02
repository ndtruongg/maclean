import Foundation
import Observation

@MainActor
@Observable
final class AppState {
    var selectedSection: NavSection = .dashboard
    var diskInfo: DiskVolumeInfo = DiskMetrics.currentVolumeInfo()
    var hasFullDiskAccess: Bool = SafetyGuard.hasFullDiskAccess()

    var systemItems: [ScanItem] = []
    var systemScannedAt: Date? = nil
    var devItems: [ScanItem] = []
    var devScannedAt: Date? = nil

    var isScanning: Bool = false
    var scanProgressText: String = ""
    var isCleaning: Bool = false
    var lastCleanupResult: CleanupResult?
    var showCleanupResultAlert: Bool = false
    var cleanupHistory: [CleanupRecord] = []

    // View UI State (stored in @Observable so builds work with CommandLineTools without SwiftUIMacros)
    var showSmartCleanConfirm: Bool = false
    var searchText: String = ""
    var selectedRiskFilter: RiskLevel? = nil
    var showCleanConfirm: Bool = false
    var newProjectRoot: String = ""
    var newExclusion: String = ""

    // Phase 2: App Manager
    var installedApps: [InstalledApp] = []
    var appsScannedAt: Date? = nil
    var appSearchText: String = ""
    var appSortOption: AppSortOption = .largest
    var onlyUnusedApps: Bool = false
    var selectedAppID: UUID? = nil
    var showAppUninstallConfirm: Bool = false

    // Phase 2: Space Lens (with persistent tree cache & FSEvents dirty tracking)
    var spaceLensCurrentPath: String = FileManager.default.homeDirectoryForCurrentUser.path
    var spaceLensNodes: [SpaceNode] = []
    var spaceLensSnapshot: SpaceLensSnapshot? = nil
    var spaceLensDirtyPaths: Set<String> = []
    var pendingSpaceLensTrashNode: SpaceNode? = nil
    var showSpaceLensTrashConfirm: Bool = false

    private var directoryWatcher: DirectoryWatcher?

    // Phase 2: Large & Unused Files
    var largeFiles: [LargeFileItem] = []
    var largeFilesScannedAt: Date? = nil
    var largeFileMinSizeMB: Int = 50
    var largeFileMinAgeDays: Int = 0
    var largeFileKindFilter: LargeFileKind = .all
    var largeFileSearchText: String = ""
    var showLargeFilesCleanConfirm: Bool = false

    var projectRoots: [String] {
        didSet { UserDefaults.standard.set(projectRoots, forKey: "maclean.projectRoots") }
    }

    var minArtifactAgeDays: Int {
        didSet { UserDefaults.standard.set(minArtifactAgeDays, forKey: "maclean.minArtifactAgeDays") }
    }

    var customExclusions: [String] {
        didSet { UserDefaults.standard.set(customExclusions, forKey: "maclean.customExclusions") }
    }

    private var scanTask: Task<Void, Never>?

    init() {
        self.projectRoots = UserDefaults.standard.stringArray(forKey: "maclean.projectRoots")
            ?? ["~/Development", "~/Projects", "~/Code"]
        let savedDays = UserDefaults.standard.integer(forKey: "maclean.minArtifactAgeDays")
        self.minArtifactAgeDays = savedDays > 0 ? savedDays : 14
        self.customExclusions = UserDefaults.standard.stringArray(forKey: "maclean.customExclusions") ?? []

        Task {
            self.cleanupHistory = await SafeCleaner.shared.loadHistory()
            if let tabsCache = await ScanCacheStore.shared.load() {
                self.systemItems = tabsCache.systemItems
                self.systemScannedAt = tabsCache.systemScannedAt
                self.devItems = tabsCache.devItems
                self.devScannedAt = tabsCache.devScannedAt
                self.installedApps = tabsCache.installedApps
                self.appsScannedAt = tabsCache.appsScannedAt
                if self.selectedAppID == nil {
                    self.selectedAppID = tabsCache.installedApps.first?.id
                }
                self.largeFiles = tabsCache.largeFiles
                self.largeFilesScannedAt = tabsCache.largeFilesScannedAt
            }
            if let cached = await SpaceLensCacheStore.shared.load() {
                self.spaceLensSnapshot = cached
                self.spaceLensCurrentPath = cached.rootPath
                self.spaceLensNodes = SpaceLensScanner.uiNodes(
                    from: cached.rootNode,
                    customExclusions: self.customExclusions
                )
                self.startWatchingSpaceLensRoot(cached.rootPath)
            }
        }
    }

    private func persistTabsCache() {
        let snapshot = TabsScanCache(
            systemItems: systemItems,
            systemScannedAt: systemScannedAt,
            devItems: devItems,
            devScannedAt: devScannedAt,
            installedApps: installedApps,
            appsScannedAt: appsScannedAt,
            largeFiles: largeFiles,
            largeFilesScannedAt: largeFilesScannedAt
        )
        Task {
            await ScanCacheStore.shared.save(snapshot)
        }
    }

    var totalSystemBytes: Int64 {
        systemItems.reduce(0) { $0 + $1.sizeBytes }
    }

    var totalDevBytes: Int64 {
        devItems.reduce(0) { $0 + $1.sizeBytes }
    }

    var totalReclaimableBytes: Int64 {
        totalSystemBytes + totalDevBytes
    }

    var totalSelectedSafeBytes: Int64 {
        (systemItems + devItems).filter { $0.isSelected }.reduce(0) { $0 + $1.sizeBytes }
    }

    var totalFreedAllTime: Int64 {
        cleanupHistory.reduce(0) { $0 + $1.freedBytes }
    }

    func refreshSystemStatus() {
        diskInfo = DiskMetrics.currentVolumeInfo()
        hasFullDiskAccess = SafetyGuard.hasFullDiskAccess()
    }

    func cancelScan() {
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
        scanProgressText = "Đã huỷ quét."
    }

    func runSmartScan() {
        scanTask?.cancel()
        isScanning = true
        scanProgressText = "Bắt đầu Smart Scan..."
        let exclusions = customExclusions
        let roots = projectRoots
        let ageDays = minArtifactAgeDays

        scanTask = Task {
            let sysResults = await Task.detached(priority: .userInitiated) {
                await SystemJunkScanner.scan(customExclusions: exclusions) { msg in
                    Task { @MainActor in self.scanProgressText = msg }
                }
            }.value

            if Task.isCancelled { return }
            self.systemItems = sysResults
            self.systemScannedAt = Date()

            let devResults = await Task.detached(priority: .userInitiated) {
                await DevUniversalScanner.scan(
                    projectRoots: roots,
                    minArtifactAgeDays: ageDays,
                    customExclusions: exclusions
                ) { msg in
                    Task { @MainActor in self.scanProgressText = msg }
                }
            }.value

            if Task.isCancelled { return }
            self.devItems = devResults
            self.devScannedAt = Date()
            self.diskInfo = DiskMetrics.currentVolumeInfo()
            self.isScanning = false
            self.scanProgressText = "Hoàn tất Smart Scan!"
            self.persistTabsCache()
        }
    }

    func scanSystemJunk() {
        scanTask?.cancel()
        isScanning = true
        scanProgressText = "Đang quét System Junk..."
        let exclusions = customExclusions

        scanTask = Task {
            let results = await Task.detached(priority: .userInitiated) {
                await SystemJunkScanner.scan(customExclusions: exclusions) { msg in
                    Task { @MainActor in self.scanProgressText = msg }
                }
            }.value

            if Task.isCancelled { return }
            self.systemItems = results
            self.systemScannedAt = Date()
            self.diskInfo = DiskMetrics.currentVolumeInfo()
            self.isScanning = false
            self.scanProgressText = ""
            self.persistTabsCache()
        }
    }

    func scanDevTools() {
        scanTask?.cancel()
        isScanning = true
        scanProgressText = "Đang quét Dev & Tools..."
        let exclusions = customExclusions
        let roots = projectRoots
        let ageDays = minArtifactAgeDays

        scanTask = Task {
            let results = await Task.detached(priority: .userInitiated) {
                await DevUniversalScanner.scan(
                    projectRoots: roots,
                    minArtifactAgeDays: ageDays,
                    customExclusions: exclusions
                ) { msg in
                    Task { @MainActor in self.scanProgressText = msg }
                }
            }.value

            if Task.isCancelled { return }
            self.devItems = results
            self.devScannedAt = Date()
            self.diskInfo = DiskMetrics.currentVolumeInfo()
            self.isScanning = false
            self.scanProgressText = ""
            self.persistTabsCache()
        }
    }

    func toggleItem(id: UUID, isDev: Bool) {
        if isDev {
            if let idx = devItems.firstIndex(where: { $0.id == id }) {
                devItems[idx].isSelected.toggle()
            }
        } else {
            if let idx = systemItems.firstIndex(where: { $0.id == id }) {
                systemItems[idx].isSelected.toggle()
            }
        }
    }

    func setSelection(isDev: Bool, onlySafe: Bool? = nil, selectAll: Bool = false) {
        let transform: (ScanItem) -> ScanItem = { item in
            var copy = item
            if let onlySafe {
                copy.isSelected = onlySafe ? (item.riskLevel == .safe) : false
            } else {
                copy.isSelected = selectAll
            }
            return copy
        }
        if isDev {
            devItems = devItems.map(transform)
        } else {
            systemItems = systemItems.map(transform)
        }
    }

    func cleanSelected(isDev: Bool, permanentDelete: Bool = false) async {
        let itemsToClean = (isDev ? devItems : systemItems).filter { $0.isSelected }
        guard !itemsToClean.isEmpty else { return }

        isCleaning = true
        let result = await SafeCleaner.shared.clean(
            items: itemsToClean,
            customExclusions: customExclusions,
            permanentDelete: permanentDelete
        )

        let cleanedIDs = Set(itemsToClean.map(\.id))
        if isDev {
            devItems.removeAll { cleanedIDs.contains($0.id) }
        } else {
            systemItems.removeAll { cleanedIDs.contains($0.id) }
        }
        persistTabsCache()

        cleanupHistory = await SafeCleaner.shared.loadHistory()
        diskInfo = DiskMetrics.currentVolumeInfo()
        lastCleanupResult = result
        showCleanupResultAlert = true
        isCleaning = false
    }

    func cleanAllSmartSelected() async {
        let itemsToClean = (systemItems + devItems).filter { $0.isSelected }
        guard !itemsToClean.isEmpty else { return }

        isCleaning = true
        let result = await SafeCleaner.shared.clean(
            items: itemsToClean,
            customExclusions: customExclusions,
            permanentDelete: false
        )

        let cleanedIDs = Set(itemsToClean.map(\.id))
        systemItems.removeAll { cleanedIDs.contains($0.id) }
        devItems.removeAll { cleanedIDs.contains($0.id) }
        persistTabsCache()

        cleanupHistory = await SafeCleaner.shared.loadHistory()
        diskInfo = DiskMetrics.currentVolumeInfo()
        lastCleanupResult = result
        showCleanupResultAlert = true
        isCleaning = false
    }

    // MARK: - Phase 2: App Manager Actions

    func scanInstalledApps() {
        scanTask?.cancel()
        isScanning = true
        scanProgressText = "Đang quét ứng dụng đã cài..."
        let exclusions = customExclusions

        scanTask = Task {
            let results = await Task.detached(priority: .userInitiated) {
                await AppManagerScanner.scan(customExclusions: exclusions) { msg in
                    Task { @MainActor in self.scanProgressText = msg }
                }
            }.value

            if Task.isCancelled { return }
            self.installedApps = results
            self.appsScannedAt = Date()
            if self.selectedAppID == nil {
                self.selectedAppID = results.first?.id
            }
            self.isScanning = false
            self.scanProgressText = ""
            self.persistTabsCache()
        }
    }

    func toggleAppBundleInclude(appID: UUID) {
        if let idx = installedApps.firstIndex(where: { $0.id == appID }) {
            installedApps[idx].includeAppBundle.toggle()
        }
    }

    func toggleAppAssociatedFile(appID: UUID, fileID: UUID) {
        guard let appIdx = installedApps.firstIndex(where: { $0.id == appID }),
              let fileIdx = installedApps[appIdx].associatedFiles.firstIndex(where: { $0.id == fileID }) else {
            return
        }
        installedApps[appIdx].associatedFiles[fileIdx].isSelected.toggle()
    }

    func uninstallSelectedApp() async {
        guard let appID = selectedAppID,
              let appIdx = installedApps.firstIndex(where: { $0.id == appID }) else {
            return
        }
        let app = installedApps[appIdx]
        var itemsToClean: [ScanItem] = []

        if app.includeAppBundle {
            itemsToClean.append(
                ScanItem(
                    name: "\(app.name).app",
                    path: app.appPath,
                    sizeBytes: app.bundleSizeBytes,
                    category: .userCaches,
                    riskLevel: .caution,
                    detail: "Application bundle"
                )
            )
        }
        for file in app.associatedFiles where file.isSelected {
            itemsToClean.append(
                ScanItem(
                    name: file.fileName,
                    path: file.path,
                    sizeBytes: file.sizeBytes,
                    category: .userCaches,
                    riskLevel: .review,
                    detail: file.locationLabel
                )
            )
        }
        guard !itemsToClean.isEmpty else { return }

        isCleaning = true
        let result = await SafeCleaner.shared.clean(
            items: itemsToClean,
            customExclusions: customExclusions,
            permanentDelete: false
        )

        if app.includeAppBundle {
            installedApps.remove(at: appIdx)
            selectedAppID = installedApps.first?.id
        } else {
            installedApps[appIdx].associatedFiles.removeAll { $0.isSelected }
        }
        persistTabsCache()

        cleanupHistory = await SafeCleaner.shared.loadHistory()
        diskInfo = DiskMetrics.currentVolumeInfo()
        lastCleanupResult = result
        showCleanupResultAlert = true
        isCleaning = false
    }

    // MARK: - Phase 2: Space Lens Actions (Persistent Cache + FSEvents + Incremental Rescan)

    var spaceLensCollapsedDirtyCount: Int {
        guard let root = spaceLensSnapshot?.rootPath, !spaceLensDirtyPaths.isEmpty else { return 0 }
        return SpaceLensScanner.collapseDirtyPaths(spaceLensDirtyPaths, under: root).count
    }

    var canNavigateSpaceLensUp: Bool {
        spaceLensCurrentPath != "/"
    }

    func navigateSpaceLensUp() {
        let parent = URL(fileURLWithPath: spaceLensCurrentPath).deletingLastPathComponent().path
        openSpaceLensPath(parent)
    }

    private func startWatchingSpaceLensRoot(_ rootPath: String) {
        if directoryWatcher == nil {
            directoryWatcher = DirectoryWatcher { [weak self] changedPaths in
                Task { @MainActor [weak self] in
                    guard let self, !self.isScanning else { return }
                    for p in changedPaths {
                        self.spaceLensDirtyPaths.insert(p)
                    }
                }
            }
        }
        directoryWatcher?.start(watching: rootPath)
    }

    /// Opens a directory instantaneously from cache if available; otherwise scans only what is missing.
    func openSpaceLensPath(_ path: String) {
        let normalized = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL.path
        spaceLensCurrentPath = normalized

        // 1. Instant 0ms cache hit if this node's children are already in the cached tree
        if let snapshot = spaceLensSnapshot,
           let cachedNode = snapshot.node(at: normalized),
           cachedNode.children != nil {
            spaceLensNodes = SpaceLensScanner.uiNodes(from: cachedNode, customExclusions: customExclusions)
            return
        }

        // 2. If inside the cached root (just deeper than cached depth), scan ONLY this subfolder and splice it in
        if let snapshot = spaceLensSnapshot,
           (normalized == snapshot.rootPath || normalized.hasPrefix(snapshot.rootPath + "/")) {
            rescanSpaceLensCurrentFolder()
            return
        }

        // 3. Outside cached root (or no cache yet): perform a full tree scan at this root
        scanSpaceLensFull(at: normalized)
    }

    /// Performs a full parallel `fts_open` tree scan at `path`, saves cache to disk, and starts FSEvents watcher.
    func scanSpaceLensFull(at path: String? = nil) {
        scanTask?.cancel()
        isScanning = true
        let target = URL(fileURLWithPath: ((path ?? spaceLensCurrentPath) as NSString).expandingTildeInPath).standardizedFileURL.path
        spaceLensCurrentPath = target
        spaceLensNodes = []
        scanProgressText = "Đang quét nhanh toàn bộ cây thư mục \(URL(fileURLWithPath: target).lastPathComponent)..."
        let exclusions = customExclusions

        scanTask = Task {
            let snapshot = await Task.detached(priority: .userInitiated) {
                await SpaceLensScanner.scanFullTree(at: target) { msg in
                    Task { @MainActor in self.scanProgressText = msg }
                }
            }.value

            if Task.isCancelled { return }
            self.spaceLensSnapshot = snapshot
            self.spaceLensDirtyPaths.removeAll()
            self.spaceLensNodes = SpaceLensScanner.uiNodes(from: snapshot.rootNode, customExclusions: exclusions)
            self.diskInfo = DiskMetrics.currentVolumeInfo()
            self.isScanning = false
            self.scanProgressText = ""
            self.startWatchingSpaceLensRoot(snapshot.rootPath)
            await SpaceLensCacheStore.shared.save(snapshot)
        }
    }

    /// Incrementally rescans ONLY the branches reported as dirty by macOS `FSEvents`.
    func refreshSpaceLensDirtyBranches() {
        guard let currentSnapshot = spaceLensSnapshot, !spaceLensDirtyPaths.isEmpty else { return }
        scanTask?.cancel()
        isScanning = true
        let dirty = spaceLensDirtyPaths
        let currentPath = spaceLensCurrentPath
        let exclusions = customExclusions
        scanProgressText = "Đang cập nhật các thư mục có thay đổi..."

        scanTask = Task {
            let updated = await Task.detached(priority: .userInitiated) {
                await SpaceLensScanner.rescanDirtyBranches(dirtyPaths: dirty, in: currentSnapshot) { msg in
                    Task { @MainActor in self.scanProgressText = msg }
                }
            }.value

            if Task.isCancelled { return }
            self.spaceLensSnapshot = updated
            self.spaceLensDirtyPaths.removeAll()
            if let node = updated.node(at: currentPath), node.children != nil {
                self.spaceLensNodes = SpaceLensScanner.uiNodes(from: node, customExclusions: exclusions)
            } else {
                self.spaceLensCurrentPath = updated.rootPath
                self.spaceLensNodes = SpaceLensScanner.uiNodes(from: updated.rootNode, customExclusions: exclusions)
            }
            self.diskInfo = DiskMetrics.currentVolumeInfo()
            self.isScanning = false
            self.scanProgressText = ""
            await SpaceLensCacheStore.shared.save(updated)
        }
    }

    /// Rescans ONLY the currently viewed folder (works at any depth, including depth 4+) and updates cache if present.
    func rescanSpaceLensCurrentFolder() {
        let target = spaceLensCurrentPath
        scanTask?.cancel()
        isScanning = true
        spaceLensNodes = []
        let exclusions = customExclusions
        scanProgressText = "Đang quét \(URL(fileURLWithPath: target).lastPathComponent)..."

        scanTask = Task {
            let result = await Task.detached(priority: .userInitiated) {
                await SpaceLensScanner.scanSingleFolder(at: target, customExclusions: exclusions) { msg in
                    Task { @MainActor in self.scanProgressText = msg }
                }
            }.value

            if Task.isCancelled { return }
            self.spaceLensNodes = result.uiNodes
            if var snapshot = self.spaceLensSnapshot,
               (target == snapshot.rootPath || target.hasPrefix(snapshot.rootPath + "/")) {
                snapshot.splice(subtree: result.treeNode)
                self.spaceLensSnapshot = snapshot
                await SpaceLensCacheStore.shared.save(snapshot)
            }
            self.spaceLensDirtyPaths = self.spaceLensDirtyPaths.filter { !$0.hasPrefix(target) }
            self.diskInfo = DiskMetrics.currentVolumeInfo()
            self.isScanning = false
            self.scanProgressText = ""
        }
    }

    func trashSpaceLensNode(_ node: SpaceNode) async {
        isCleaning = true
        let item = ScanItem(
            name: node.name,
            path: node.path,
            sizeBytes: node.sizeBytes,
            category: .userCaches,
            riskLevel: .review,
            detail: "Space Lens"
        )
        let result = await SafeCleaner.shared.clean(
            items: [item],
            customExclusions: customExclusions,
            permanentDelete: false
        )
        if result.succeededCount > 0 {
            spaceLensNodes.removeAll { $0.id == node.id }
            if var snapshot = spaceLensSnapshot {
                snapshot.removePath(node.path)
                spaceLensSnapshot = snapshot
                await SpaceLensCacheStore.shared.save(snapshot)
            }
        }
        cleanupHistory = await SafeCleaner.shared.loadHistory()
        diskInfo = DiskMetrics.currentVolumeInfo()
        lastCleanupResult = result
        showCleanupResultAlert = true
        isCleaning = false
    }

    // MARK: - Phase 2: Large & Unused Actions

    func scanLargeUnusedFiles() {
        scanTask?.cancel()
        isScanning = true
        scanProgressText = "Đang quét file dung lượng lớn..."
        let minMB = largeFileMinSizeMB
        let exclusions = customExclusions

        scanTask = Task {
            let results = await Task.detached(priority: .userInitiated) {
                await LargeUnusedScanner.scan(minSizeMB: minMB, customExclusions: exclusions) { msg in
                    Task { @MainActor in self.scanProgressText = msg }
                }
            }.value

            if Task.isCancelled { return }
            self.largeFiles = results
            self.largeFilesScannedAt = Date()
            self.isScanning = false
            self.scanProgressText = ""
            self.persistTabsCache()
        }
    }

    func toggleLargeFile(id: UUID) {
        if let idx = largeFiles.firstIndex(where: { $0.id == id }) {
            largeFiles[idx].isSelected.toggle()
        }
    }

    func cleanSelectedLargeFiles() async {
        let selected = largeFiles.filter(\.isSelected)
        guard !selected.isEmpty else { return }

        isCleaning = true
        let scanItems = selected.map {
            ScanItem(
                name: $0.name,
                path: $0.path,
                sizeBytes: $0.sizeBytes,
                category: .installers,
                riskLevel: .caution,
                detail: $0.kind.rawValue
            )
        }
        let result = await SafeCleaner.shared.clean(
            items: scanItems,
            customExclusions: customExclusions,
            permanentDelete: false
        )
        let ids = Set(selected.map(\.id))
        largeFiles.removeAll { ids.contains($0.id) }
        persistTabsCache()
        cleanupHistory = await SafeCleaner.shared.loadHistory()
        diskInfo = DiskMetrics.currentVolumeInfo()
        lastCleanupResult = result
        showCleanupResultAlert = true
        isCleaning = false
    }
}
