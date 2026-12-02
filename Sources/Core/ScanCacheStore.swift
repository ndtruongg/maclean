import Foundation

struct TabsScanCache: Codable {
    var systemItems: [ScanItem] = []
    var systemScannedAt: Date? = nil

    var devItems: [ScanItem] = []
    var devScannedAt: Date? = nil

    var installedApps: [InstalledApp] = []
    var appsScannedAt: Date? = nil

    var largeFiles: [LargeFileItem] = []
    var largeFilesScannedAt: Date? = nil
}

/// Persists last-scan results for System Junk, Dev & Tools, App Manager, and Large & Unused Files,
/// pruning any paths that were removed outside of Maclean when loading.
actor ScanCacheStore {
    static let shared = ScanCacheStore()

    private let cacheURL: URL = {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = appSupport.appendingPathComponent("Maclean", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("scan-cache.json")
    }()

    func load() -> TabsScanCache? {
        guard let data = try? Data(contentsOf: cacheURL),
              var cache = try? JSONDecoder().decode(TabsScanCache.self, from: data) else {
            return nil
        }

        let fm = FileManager.default

        cache.systemItems = cache.systemItems.filter { item in
            item.actionType == .dockerPrune || fm.fileExists(atPath: item.path)
        }
        cache.devItems = cache.devItems.filter { item in
            item.actionType == .dockerPrune || fm.fileExists(atPath: item.path)
        }
        cache.installedApps = cache.installedApps.compactMap { app in
            guard fm.fileExists(atPath: app.appPath) else { return nil }
            var copy = app
            copy.associatedFiles = app.associatedFiles.filter { fm.fileExists(atPath: $0.path) }
            return copy
        }
        cache.largeFiles = cache.largeFiles.filter { fm.fileExists(atPath: $0.path) }

        return cache
    }

    func save(_ cache: TabsScanCache) {
        if let data = try? JSONEncoder().encode(cache) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }
}
