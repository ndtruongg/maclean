import Foundation

struct AppManagerScanner {
    private struct LibraryLocation {
        let label: String
        let relativePath: String
    }

    private static let libraryLocations: [LibraryLocation] = [
        LibraryLocation(label: "Application Support", relativePath: "Library/Application Support"),
        LibraryLocation(label: "Caches", relativePath: "Library/Caches"),
        LibraryLocation(label: "HTTPStorages", relativePath: "Library/HTTPStorages"),
        LibraryLocation(label: "Preferences", relativePath: "Library/Preferences"),
        LibraryLocation(label: "Containers", relativePath: "Library/Containers"),
        LibraryLocation(label: "Group Containers", relativePath: "Library/Group Containers"),
        LibraryLocation(label: "Saved State", relativePath: "Library/Saved Application State"),
        LibraryLocation(label: "Logs", relativePath: "Library/Logs"),
        LibraryLocation(label: "WebKit", relativePath: "Library/WebKit"),
        LibraryLocation(label: "LaunchAgents", relativePath: "Library/LaunchAgents")
    ]

    static func scan(
        customExclusions: [String],
        onProgress: @Sendable (String) -> Void
    ) async -> [InstalledApp] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser

        onProgress("Đang lập chỉ mục ~/Library...")
        // Pre-index all library entries once for fast matching
        var indexedLibrary: [(location: String, url: URL, lowerName: String)] = []
        for loc in libraryLocations {
            let dir = home.appendingPathComponent(loc.relativePath)
            guard let entries = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
                continue
            }
            for entry in entries {
                if SafetyGuard.isProtected(path: entry.path, customExclusions: customExclusions) { continue }
                indexedLibrary.append((loc.label, entry, entry.lastPathComponent.lowercased()))
            }
        }

        // Collect installed .app bundles
        var appURLs: [URL] = []
        let searchRoots = [
            URL(fileURLWithPath: "/Applications"),
            home.appendingPathComponent("Applications")
        ]
        for root in searchRoots {
            guard let entries = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
                continue
            }
            for entry in entries {
                if entry.pathExtension.lowercased() == "app" {
                    appURLs.append(entry)
                }
            }
        }

        var apps: [InstalledApp] = []
        apps.reserveCapacity(appURLs.count)

        for (idx, appURL) in appURLs.enumerated() {
            if Task.isCancelled { return apps }
            let rawName = appURL.deletingPathExtension().lastPathComponent
            onProgress("Đang phân tích (\(idx + 1)/\(appURLs.count)): \(rawName)...")

            let infoPlistURL = appURL.appendingPathComponent("Contents/Info.plist")
            let plist = NSDictionary(contentsOf: infoPlistURL) as? [String: Any]
            let bundleID = plist?["CFBundleIdentifier"] as? String
            let version = (plist?["CFBundleShortVersionString"] as? String) ?? (plist?["CFBundleVersion"] as? String)
            let displayName = (plist?["CFBundleDisplayName"] as? String)
                ?? (plist?["CFBundleName"] as? String)
                ?? rawName

            let bundleSize = DiskMetrics.allocatedSize(at: appURL)
            let lastUsed = SpotlightHelper.lastUsedDate(for: appURL)

            // Match associated files in ~/Library
            var associated: [AppAssociatedFile] = []
            var seenPaths = Set<String>()
            let tokens = matchingTokens(appName: rawName, displayName: displayName, bundleID: bundleID)

            for entry in indexedLibrary {
                if Task.isCancelled { return apps }
                if seenPaths.contains(entry.url.path) { continue }
                if matches(entryName: entry.lowerName, bundleID: bundleID?.lowercased(), tokens: tokens) {
                    seenPaths.insert(entry.url.path)
                    let size = DiskMetrics.allocatedSize(at: entry.url)
                    if size > 0 {
                        associated.append(
                            AppAssociatedFile(
                                path: entry.url.path,
                                locationLabel: entry.location,
                                sizeBytes: size,
                                isSelected: true
                            )
                        )
                    }
                }
            }

            associated.sort { $0.sizeBytes > $1.sizeBytes }

            apps.append(
                InstalledApp(
                    name: displayName,
                    bundleIdentifier: bundleID,
                    version: version,
                    appPath: appURL.path,
                    bundleSizeBytes: bundleSize,
                    lastUsedDate: lastUsed,
                    associatedFiles: associated
                )
            )
        }

        return apps.sorted { $0.totalSizeBytes > $1.totalSizeBytes }
    }

    private static func matchingTokens(appName: String, displayName: String, bundleID: String?) -> [String] {
        var set = Set<String>()
        let genericWords: Set<String> = ["app", "mac", "macos", "helper", "client", "desktop", "studio", "pro", "lite", "free", "apple", "com", "org", "net", "io"]

        for candidate in [appName, displayName] {
            let clean = candidate.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if clean.count >= 4 && !genericWords.contains(clean) {
                set.insert(clean)
                let noSpaces = clean.replacingOccurrences(of: " ", with: "")
                if noSpaces.count >= 4 {
                    set.insert(noSpaces)
                }
            }
        }

        if let bid = bundleID?.lowercased(), bid.count >= 6 {
            set.insert(bid)
            if let lastPart = bid.split(separator: ".").last.map(String.init),
               lastPart.count >= 5,
               !genericWords.contains(lastPart) {
                set.insert(lastPart)
            }
        }
        return Array(set)
    }

    private static func matches(entryName: String, bundleID: String?, tokens: [String]) -> Bool {
        if let bid = bundleID, !bid.isEmpty {
            if entryName == bid || entryName.hasPrefix(bid + ".") || entryName.contains(bid) {
                return true
            }
        }
        for token in tokens {
            if entryName == token || entryName == "\(token).plist" || entryName.hasPrefix(token + ".") {
                return true
            }
        }
        return false
    }
}
