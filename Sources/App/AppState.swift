import Foundation
import Observation

@MainActor
@Observable
final class AppState {
    var selectedSection: NavSection = .dashboard
    var diskInfo: DiskVolumeInfo = DiskMetrics.currentVolumeInfo()
    var hasFullDiskAccess: Bool = SafetyGuard.hasFullDiskAccess()

    var systemItems: [ScanItem] = []
    var devItems: [ScanItem] = []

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
    var appSearchText: String = ""
    var appSortOption: AppSortOption = .largest
    var onlyUnusedApps: Bool = false
    var selectedAppID: UUID? = nil
    var showAppUninstallConfirm: Bool = false

    // Phase 2: Space Lens
    var spaceLensCurrentPath: String = FileManager.default.homeDirectoryForCurrentUser.path
    var spaceLensNodes: [SpaceNode] = []
    var pendingSpaceLensTrashNode: SpaceNode? = nil
    var showSpaceLensTrashConfirm: Bool = false

    // Phase 2: Large & Unused Files
    var largeFiles: [LargeFileItem] = []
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
            self.diskInfo = DiskMetrics.currentVolumeInfo()
            self.isScanning = false
            self.scanProgressText = "Hoàn tất Smart Scan!"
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
            self.diskInfo = DiskMetrics.currentVolumeInfo()
            self.isScanning = false
            self.scanProgressText = ""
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
            self.diskInfo = DiskMetrics.currentVolumeInfo()
            self.isScanning = false
            self.scanProgressText = ""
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
            if self.selectedAppID == nil {
                self.selectedAppID = results.first?.id
            }
            self.isScanning = false
            self.scanProgressText = ""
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

        cleanupHistory = await SafeCleaner.shared.loadHistory()
        diskInfo = DiskMetrics.currentVolumeInfo()
        lastCleanupResult = result
        showCleanupResultAlert = true
        isCleaning = false
    }

    // MARK: - Phase 2: Space Lens Actions

    var canNavigateSpaceLensUp: Bool {
        spaceLensCurrentPath != "/"
    }

    func navigateSpaceLensUp() {
        let parent = URL(fileURLWithPath: spaceLensCurrentPath).deletingLastPathComponent().path
        scanSpaceLens(at: parent)
    }

    func scanSpaceLens(at path: String) {
        scanTask?.cancel()
        isScanning = true
        spaceLensCurrentPath = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL.path
        spaceLensNodes = []
        scanProgressText = "Đang đo dung lượng \(spaceLensCurrentPath)..."
        let targetPath = spaceLensCurrentPath
        let exclusions = customExclusions

        scanTask = Task {
            let results = await Task.detached(priority: .userInitiated) {
                await SpaceLensScanner.scanDirectory(at: targetPath, customExclusions: exclusions) { msg in
                    Task { @MainActor in self.scanProgressText = msg }
                }
            }.value

            if Task.isCancelled { return }
            self.spaceLensNodes = results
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
            self.isScanning = false
            self.scanProgressText = ""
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
        cleanupHistory = await SafeCleaner.shared.loadHistory()
        diskInfo = DiskMetrics.currentVolumeInfo()
        lastCleanupResult = result
        showCleanupResultAlert = true
        isCleaning = false
    }
}
