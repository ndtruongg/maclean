import Foundation

struct DevUniversalScanner {
    /// Well-known regenerable build / dependency folder names across ecosystems
    private static let projectArtifactNames: [String: String] = [
        "node_modules": "Node.js dependencies (npm/pnpm/yarn/bun)",
        ".next": "Next.js build cache",
        ".nuxt": "Nuxt build cache",
        ".svelte-kit": "SvelteKit build cache",
        ".turbo": "Turborepo cache",
        ".parcel-cache": "Parcel bundler cache",
        ".angular": "Angular build cache",
        "target": "Rust / Cargo / Maven build output",
        ".venv": "Python virtual environment",
        "venv": "Python virtual environment",
        "__pycache__": "Python bytecode cache",
        ".gradle": "Gradle local project cache",
        "build": "Project build directory",
        "dist": "Project distribution build",
        "Pods": "CocoaPods dependencies",
        ".dart_tool": "Dart / Flutter tool cache",
        "DerivedData": "Xcode build intermediates"
    ]

    /// Known safe hidden dotfolders that are purely caches
    private static let safeDotfolderCaches: [String: String] = [
        ".npm": "npm package cache",
        ".yarn": "Yarn package cache",
        ".pnpm-store": "pnpm content-addressable store",
        ".bun": "Bun package cache",
        ".gradle": "Gradle global cache & wrapper",
        ".pub-cache": "Dart / Flutter pub cache",
        ".nuget": "NuGet package cache",
        ".ivy2": "Scala / Ivy cache",
        ".sbt": "SBT build cache"
    ]

    static func scan(
        projectRoots: [String],
        minArtifactAgeDays: Int,
        customExclusions: [String],
        onProgress: @Sendable (String) -> Void
    ) async -> [ScanItem] {
        var results: [ScanItem] = []
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser

        // TIER 1A: Universal Tool Caches (~/.cache/* + known dev caches in ~/Library/Caches)
        onProgress("Đang quét Universal Tool Caches (~/.cache)...")
        let dotCacheDir = home.appendingPathComponent(".cache")
        if let entries = try? fm.contentsOfDirectory(at: dotCacheDir, includingPropertiesForKeys: nil, options: []) {
            for entry in entries {
                if Task.isCancelled { return results }
                let path = entry.path
                if SafetyGuard.isProtected(path: path, customExclusions: customExclusions) { continue }
                let size = DiskMetrics.allocatedSize(at: entry)
                guard size >= 5 * 1024 * 1024 else { continue }
                results.append(
                    ScanItem(
                        name: "~/.cache/\(entry.lastPathComponent)",
                        path: path,
                        sizeBytes: size,
                        category: .universalDevCaches,
                        riskLevel: .safe,
                        detail: "Universal Unix/CLI cache (tự động phát hiện)",
                        lastModified: DiskMetrics.modificationDate(at: entry)
                    )
                )
            }
        }

        let devLibCaches: [(String, String)] = [
            ("Library/Caches/Homebrew", "Homebrew download cache"),
            ("Library/Caches/CocoaPods", "CocoaPods specs & pod cache"),
            ("Library/Caches/pip", "Python pip cache"),
            ("Library/Caches/org.swift.swiftpm", "Swift Package Manager cache"),
            ("Library/Caches/Yarn", "Yarn cache"),
            ("Library/Caches/pnpm", "pnpm cache"),
            ("Library/Caches/ms-playwright", "Playwright browser binaries cache"),
            ("Library/Caches/go-build", "Go build cache"),
            ("Library/Caches/com.apple.dt.Xcode", "Xcode internal cache")
        ]
        for (relPath, desc) in devLibCaches {
            if Task.isCancelled { return results }
            let url = home.appendingPathComponent(relPath)
            guard fm.fileExists(atPath: url.path) else { continue }
            if SafetyGuard.isProtected(path: url.path, customExclusions: customExclusions) { continue }
            let size = DiskMetrics.allocatedSize(at: url)
            guard size >= 5 * 1024 * 1024 else { continue }
            results.append(
                ScanItem(
                    name: url.lastPathComponent,
                    path: url.path,
                    sizeBytes: size,
                    category: .universalDevCaches,
                    riskLevel: .safe,
                    detail: desc,
                    lastModified: DiskMetrics.modificationDate(at: url)
                )
            )
        }

        // TIER 1B: Universal Hidden Tool Dotfolders (~/.*)
        onProgress("Đang quét tất cả thư mục ẩn ~/.* ...")
        let ignoredDotfolders: Set<String> = [
            ".Trash", ".cache", ".config", ".local", ".ssh", ".gnupg", ".aws", ".kube",
            ".DS_Store", ".CFUserTextEncoding", ".zsh_sessions", ".git"
        ]
        if let entries = try? fm.contentsOfDirectory(at: home, includingPropertiesForKeys: [.isDirectoryKey], options: []) {
            for entry in entries {
                if Task.isCancelled { return results }
                let name = entry.lastPathComponent
                guard name.hasPrefix("."), !ignoredDotfolders.contains(name) else { continue }
                let vals = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard vals?.isDirectory == true, vals?.isSymbolicLink != true else { continue }
                if SafetyGuard.isProtected(path: entry.path, customExclusions: customExclusions) { continue }

                let size = DiskMetrics.allocatedSize(at: entry)
                guard size >= 30 * 1024 * 1024 else { continue } // >= 30 MB

                if let safeDesc = safeDotfolderCaches[name] {
                    results.append(
                        ScanItem(
                            name: "~/\(name)",
                            path: entry.path,
                            sizeBytes: size,
                            category: .hiddenDotfolders,
                            riskLevel: .safe,
                            detail: "\(safeDesc) — tự tải lại khi cần",
                            lastModified: DiskMetrics.modificationDate(at: entry)
                        )
                    )
                } else {
                    results.append(
                        ScanItem(
                            name: "~/\(name)",
                            path: entry.path,
                            sizeBytes: size,
                            category: .hiddenDotfolders,
                            riskLevel: .review,
                            detail: "Thư mục ẩn của công cụ/SDK (tự phát hiện) — kiểm tra trước khi xoá",
                            lastModified: DiskMetrics.modificationDate(at: entry)
                        )
                    )
                }
            }
        }

        // TIER 2A: Xcode & Apple Developer Smart Handler
        onProgress("Đang quét Xcode & Simulators...")
        let xcodeItems: [(String, String, RiskLevel, String)] = [
            ("Library/Developer/Xcode/DerivedData", "Xcode DerivedData", .safe, "Dữ liệu build tạm của Xcode — hoàn toàn an toàn để dọn"),
            ("Library/Developer/CoreSimulator/Caches", "CoreSimulator Caches", .safe, "Cache bộ giả lập iOS/watchOS"),
            ("Library/Developer/Xcode/iOS DeviceSupport", "iOS DeviceSupport", .review, "Debug symbols cho các phiên bản iOS cũ"),
            ("Library/Developer/Xcode/Archives", "Xcode Archives", .caution, "Bản build lưu trữ (.xcarchive) — cân nhắc trước khi xoá")
        ]
        for (relPath, title, risk, desc) in xcodeItems {
            if Task.isCancelled { return results }
            let url = home.appendingPathComponent(relPath)
            guard fm.fileExists(atPath: url.path) else { continue }
            if SafetyGuard.isProtected(path: url.path, customExclusions: customExclusions) { continue }
            let size = DiskMetrics.allocatedSize(at: url)
            guard size >= 10 * 1024 * 1024 else { continue }
            results.append(
                ScanItem(
                    name: title,
                    path: url.path,
                    sizeBytes: size,
                    category: .xcodeData,
                    riskLevel: risk,
                    detail: desc,
                    lastModified: DiskMetrics.modificationDate(at: url)
                )
            )
        }

        // TIER 1C: Heuristic Project Build Artifacts across user project roots
        onProgress("Đang quét Build Artifacts trong thư mục dự án...")
        let cutoffDate = Calendar.current.date(byAdding: .day, value: -minArtifactAgeDays, to: Date()) ?? Date()
        for rootPath in projectRoots {
            if Task.isCancelled { return results }
            let expanded = (rootPath as NSString).expandingTildeInPath
            let rootURL = URL(fileURLWithPath: expanded)
            guard fm.fileExists(atPath: rootURL.path) else { continue }
            scanProjectArtifacts(
                in: rootURL,
                depth: 0,
                maxDepth: 3,
                cutoffDate: cutoffDate,
                customExclusions: customExclusions,
                results: &results
            )
        }

        // TIER 2B: Docker Smart Handler (non-blocking best-effort)
        onProgress("Đang kiểm tra Docker...")
        if let dockerItem = probeDockerReclaimable() {
            results.append(dockerItem)
        }

        return results.sorted { $0.sizeBytes > $1.sizeBytes }
    }

    private static func scanProjectArtifacts(
        in directory: URL,
        depth: Int,
        maxDepth: Int,
        cutoffDate: Date,
        customExclusions: [String],
        results: inout [ScanItem]
    ) {
        guard depth <= maxDepth, !Task.isCancelled else { return }
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey],
            options: []
        ) else { return }

        for entry in entries {
            if Task.isCancelled { return }
            let vals = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey])
            guard vals?.isDirectory == true, vals?.isSymbolicLink != true else { continue }
            let name = entry.lastPathComponent
            if name == ".git" { continue }
            if SafetyGuard.isProtected(path: entry.path, customExclusions: customExclusions) { continue }

            if let artifactDesc = projectArtifactNames[name] {
                let size = DiskMetrics.allocatedSize(at: entry)
                guard size >= 20 * 1024 * 1024 else { continue } // >= 20 MB
                let modDate = vals?.contentModificationDate
                let isOld = (modDate ?? Date()) < cutoffDate
                let projectName = directory.lastPathComponent
                let ageNote = isOld ? "Dự án lâu chưa sửa" : "Dự án gần đây"
                results.append(
                    ScanItem(
                        name: "\(projectName)/\(name)",
                        path: entry.path,
                        sizeBytes: size,
                        category: .projectArtifacts,
                        riskLevel: isOld ? .safe : .review,
                        detail: "\(artifactDesc) • \(ageNote)",
                        lastModified: modDate,
                        isSelected: isOld
                    )
                )
                // Do not recurse inside node_modules / target / build
                continue
            }

            if depth < maxDepth {
                scanProjectArtifacts(
                    in: entry,
                    depth: depth + 1,
                    maxDepth: maxDepth,
                    cutoffDate: cutoffDate,
                    customExclusions: customExclusions,
                    results: &results
                )
            }
        }
    }

    private static func probeDockerReclaimable() -> ScanItem? {
        let dockerPaths = ["/usr/local/bin/docker", "/opt/homebrew/bin/docker", "/Applications/Docker.app/Contents/Resources/bin/docker"]
        guard let dockerBin = dockerPaths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            return nil
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: dockerBin)
        process.arguments = ["system", "df", "--format", "{{.Type}}|{{.Reclaimable}}"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()

        do {
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let output = String(data: data, encoding: .utf8) else { return nil }
            var totalReclaimable: Int64 = 0
            for line in output.split(separator: "\n") {
                let parts = line.split(separator: "|")
                guard parts.count == 2 else { continue }
                let sizeToken = parts[1].split(separator: " ").first.map(String.init) ?? ""
                totalReclaimable += parseHumanSize(sizeToken)
            }
            guard totalReclaimable >= 20 * 1024 * 1024 else { return nil }
            return ScanItem(
                name: "Docker Build Cache & Dangling Images",
                path: "docker://prune",
                sizeBytes: totalReclaimable,
                category: .dockerData,
                riskLevel: .review,
                detail: "Chạy `docker builder prune` & `docker image prune` an toàn",
                actionType: .dockerPrune
            )
        } catch {
            return nil
        }
    }

    private static func parseHumanSize(_ str: String) -> Int64 {
        let upper = str.uppercased()
        let multipliers: [(String, Double)] = [
            ("TB", 1_000_000_000_000),
            ("GB", 1_000_000_000),
            ("MB", 1_000_000),
            ("KB", 1_000),
            ("B", 1)
        ]
        for (suffix, mult) in multipliers where upper.hasSuffix(suffix) {
            let numStr = upper.replacingOccurrences(of: suffix, with: "")
            if let value = Double(numStr) {
                return Int64(value * mult)
            }
        }
        return 0
    }
}
