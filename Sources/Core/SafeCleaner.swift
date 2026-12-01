import Foundation

actor SafeCleaner {
    static let shared = SafeCleaner()

    private let historyURL: URL = {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = appSupport.appendingPathComponent("Maclean", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("history.json")
    }()

    func loadHistory() -> [CleanupRecord] {
        guard let data = try? Data(contentsOf: historyURL),
              let records = try? JSONDecoder().decode([CleanupRecord].self, from: data) else {
            return []
        }
        return records.sorted { $0.date > $1.date }
    }

    private func saveHistory(_ records: [CleanupRecord]) {
        if let data = try? JSONEncoder().encode(records) {
            try? data.write(to: historyURL, options: .atomic)
        }
    }

    func clean(items: [ScanItem], customExclusions: [String], permanentDelete: Bool = false) async -> CleanupResult {
        var succeeded = 0
        var failed = 0
        var freed: Int64 = 0
        var errors: [String] = []
        let fm = FileManager.default
        let homeTrash = fm.homeDirectoryForCurrentUser.appendingPathComponent(".Trash").standardizedFileURL.path

        for item in items {
            switch item.actionType {
            case .dockerPrune:
                do {
                    try runDockerPrune()
                    succeeded += 1
                    freed += item.sizeBytes
                } catch {
                    failed += 1
                    errors.append("\(item.name): \(error.localizedDescription)")
                }

            case .trashPath:
                let standardized = URL(fileURLWithPath: item.path).standardizedFileURL.path
                if SafetyGuard.isProtected(path: standardized, customExclusions: customExclusions) {
                    failed += 1
                    errors.append("Bị chặn bởi SafetyGuard: \(item.name)")
                    continue
                }

                let url = URL(fileURLWithPath: standardized)
                guard fm.fileExists(atPath: standardized) else {
                    continue
                }

                do {
                    if standardized == homeTrash {
                        // Empty contents of Trash directly
                        let contents = try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
                        for entry in contents {
                            try fm.removeItem(at: entry)
                        }
                    } else if permanentDelete {
                        try fm.removeItem(at: url)
                    } else {
                        var resultingURL: NSURL?
                        try fm.trashItem(at: url, resultingItemURL: &resultingURL)
                    }
                    succeeded += 1
                    freed += item.sizeBytes
                } catch {
                    failed += 1
                    errors.append("\(item.name): \(error.localizedDescription)")
                }
            }
        }

        if succeeded > 0 {
            var history = loadHistory()
            let categories = Set(items.map { $0.category.rawValue }).sorted().joined(separator: ", ")
            history.insert(
                CleanupRecord(
                    itemCount: succeeded,
                    freedBytes: freed,
                    summary: categories.isEmpty ? "Cleanup" : categories
                ),
                at: 0
            )
            if history.count > 100 {
                history = Array(history.prefix(100))
            }
            saveHistory(history)
        }

        return CleanupResult(
            succeededCount: succeeded,
            failedCount: failed,
            freedBytes: freed,
            errors: errors
        )
    }

    private func runDockerPrune() throws {
        let dockerPaths = ["/usr/local/bin/docker", "/opt/homebrew/bin/docker", "/Applications/Docker.app/Contents/Resources/bin/docker"]
        guard let dockerBin = dockerPaths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw NSError(domain: "Maclean", code: 1, userInfo: [NSLocalizedDescriptionKey: "Không tìm thấy Docker CLI."])
        }

        for args in [["builder", "prune", "-f"], ["image", "prune", "-f"]] {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: dockerBin)
            process.arguments = args
            let pipe = Pipe()
            process.standardError = pipe
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus != 0 {
                let errData = pipe.fileHandleForReading.readDataToEndOfFile()
                let msg = String(data: errData, encoding: .utf8) ?? "Docker prune failed"
                throw NSError(domain: "Maclean", code: Int(process.terminationStatus), userInfo: [NSLocalizedDescriptionKey: msg.trimmingCharacters(in: .whitespacesAndNewlines)])
            }
        }
    }
}
