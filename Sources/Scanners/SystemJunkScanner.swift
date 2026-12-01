import Foundation

struct SystemJunkScanner {
    static func scan(
        customExclusions: [String],
        onProgress: @Sendable (String) -> Void
    ) async -> [ScanItem] {
        var results: [ScanItem] = []
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser

        // 1. User App Caches (~/Library/Caches/*)
        onProgress("Đang quét User App Caches...")
        let cachesDir = home.appendingPathComponent("Library/Caches")
        let browserCachePrefixes = [
            "Google/Chrome", "com.google.Chrome", "BraveSoftware", "Microsoft Edge",
            "Firefox", "company.thebrowser.Browser", "com.apple.Safari"
        ]
        if let entries = try? fm.contentsOfDirectory(at: cachesDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            for entry in entries {
                if Task.isCancelled { return results }
                let path = entry.path
                if SafetyGuard.isProtected(path: path, customExclusions: customExclusions) { continue }
                // Skip dev-specific caches handled by DevUniversalScanner to avoid duplicates
                let name = entry.lastPathComponent
                if ["Homebrew", "CocoaPods", "pip", "org.swift.swiftpm", "Yarn", "pnpm", "ms-playwright", "go-build", "com.apple.dt.Xcode"].contains(name) {
                    continue
                }
                let size = DiskMetrics.allocatedSize(at: entry)
                guard size >= 5 * 1024 * 1024 else { continue } // >= 5 MB
                let isBrowser = browserCachePrefixes.contains { name.localizedCaseInsensitiveContains($0) }
                results.append(
                    ScanItem(
                        name: name,
                        path: path,
                        sizeBytes: size,
                        category: isBrowser ? .browserCaches : .userCaches,
                        riskLevel: .safe,
                        detail: isBrowser ? "Cache trình duyệt (tự tạo lại khi duyệt web)" : "Cache ứng dụng (an toàn để dọn)",
                        lastModified: DiskMetrics.modificationDate(at: entry)
                    )
                )
            }
        }

        // 2. User Logs (~/Library/Logs/*)
        onProgress("Đang quét Logs & Crash Reports...")
        let logsDir = home.appendingPathComponent("Library/Logs")
        if let entries = try? fm.contentsOfDirectory(at: logsDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            for entry in entries {
                if Task.isCancelled { return results }
                let path = entry.path
                if SafetyGuard.isProtected(path: path, customExclusions: customExclusions) { continue }
                let size = DiskMetrics.allocatedSize(at: entry)
                guard size >= 1 * 1024 * 1024 else { continue } // >= 1 MB
                results.append(
                    ScanItem(
                        name: entry.lastPathComponent,
                        path: path,
                        sizeBytes: size,
                        category: .userLogs,
                        riskLevel: .safe,
                        detail: "Nhật ký hệ thống / ứng dụng",
                        lastModified: DiskMetrics.modificationDate(at: entry)
                    )
                )
            }
        }

        // 3. Trash (~/.Trash)
        onProgress("Đang kiểm tra Thùng rác...")
        let trashURL = home.appendingPathComponent(".Trash")
        if fm.fileExists(atPath: trashURL.path) {
            let trashSize = DiskMetrics.allocatedSize(at: trashURL)
            if trashSize > 0 {
                results.append(
                    ScanItem(
                        name: "Trash (Thùng rác)",
                        path: trashURL.path,
                        sizeBytes: trashSize,
                        category: .trash,
                        riskLevel: .safe,
                        detail: "Các file đã xoá đang nằm trong Thùng rác",
                        lastModified: DiskMetrics.modificationDate(at: trashURL)
                    )
                )
            }
        }

        // 4. Old Installers (.dmg, .pkg, .iso) in Downloads & Desktop
        onProgress("Đang tìm bộ cài đặt bỏ quên (.dmg, .pkg)...")
        let installerExts: Set<String> = ["dmg", "pkg", "iso", "mpkg"]
        for folderName in ["Downloads", "Desktop"] {
            let folderURL = home.appendingPathComponent(folderName)
            if let entries = try? fm.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]) {
                for entry in entries {
                    if Task.isCancelled { return results }
                    let ext = entry.pathExtension.lowercased()
                    guard installerExts.contains(ext) else { continue }
                    let path = entry.path
                    if SafetyGuard.isProtected(path: path, customExclusions: customExclusions) { continue }
                    let size = DiskMetrics.allocatedSize(at: entry)
                    guard size >= 1 * 1024 * 1024 else { continue }
                    results.append(
                        ScanItem(
                            name: entry.lastPathComponent,
                            path: path,
                            sizeBytes: size,
                            category: .installers,
                            riskLevel: .review,
                            detail: "File cài đặt trong ~/\(folderName) — thường không cần giữ sau khi cài xong",
                            lastModified: DiskMetrics.modificationDate(at: entry)
                        )
                    )
                }
            }
        }

        // 5. iOS / iPadOS Backups
        onProgress("Đang kiểm tra bản sao lưu iOS...")
        let backupsDir = home.appendingPathComponent("Library/Application Support/MobileSync/Backup")
        if let entries = try? fm.contentsOfDirectory(at: backupsDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            for entry in entries {
                if Task.isCancelled { return results }
                let size = DiskMetrics.allocatedSize(at: entry)
                guard size >= 10 * 1024 * 1024 else { continue }
                results.append(
                    ScanItem(
                        name: "iOS Backup (\(entry.lastPathComponent.prefix(8))...)",
                        path: entry.path,
                        sizeBytes: size,
                        category: .iosBackups,
                        riskLevel: .caution,
                        detail: "Bản sao lưu thiết bị iOS/iPadOS — kiểm tra kỹ trước khi xoá",
                        lastModified: DiskMetrics.modificationDate(at: entry)
                    )
                )
            }
        }

        return results.sorted { $0.sizeBytes > $1.sizeBytes }
    }
}
