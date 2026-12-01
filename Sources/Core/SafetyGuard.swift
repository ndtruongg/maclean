import AppKit
import Foundation

enum SafetyGuard {
    private static var homePath: String {
        FileManager.default.homeDirectoryForCurrentUser.path
    }

    /// Hard-coded critical system & credential paths that Maclean will NEVER delete.
    private static var protectedPrefixes: [String] {
        [
            "/System",
            "/usr",
            "/bin",
            "/sbin",
            "/private/var/db",
            "/Library/Apple",
            "\(homePath)/.ssh",
            "\(homePath)/.gnupg",
            "\(homePath)/.aws",
            "\(homePath)/.kube",
            "\(homePath)/.config/gh",
            "\(homePath)/Library/Keychains",
            "\(homePath)/Pictures/Photos Library.photoslibrary"
        ]
    }

    private static var protectedExactPaths: Set<String> {
        [
            "/",
            "/Applications",
            "/Users",
            "/Library",
            homePath,
            "\(homePath)/Desktop",
            "\(homePath)/Documents",
            "\(homePath)/Downloads",
            "\(homePath)/Library",
            "\(homePath)/Library/Caches",
            "\(homePath)/Library/Logs",
            "\(homePath)/Library/Application Support",
            "\(homePath)/Library/Preferences",
            "\(homePath)/Library/Developer",
            "\(homePath)/.cache",
            "\(homePath)/.config",
            "\(homePath)/.local"
        ]
    }

    static func isProtected(path: String, customExclusions: [String] = []) -> Bool {
        let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
        if protectedExactPaths.contains(standardized) {
            return true
        }
        for prefix in protectedPrefixes {
            if standardized == prefix || standardized.hasPrefix(prefix + "/") {
                return true
            }
        }
        for exclusion in customExclusions where !exclusion.isEmpty {
            let cleanExcl = URL(fileURLWithPath: (exclusion as NSString).expandingTildeInPath).standardizedFileURL.path
            if standardized == cleanExcl || standardized.hasPrefix(cleanExcl + "/") {
                return true
            }
        }
        return false
    }

    /// Best-effort check for Full Disk Access by attempting to list protected user folders.
    static func hasFullDiskAccess() -> Bool {
        let fm = FileManager.default
        let probePaths = [
            "\(homePath)/Library/Safari",
            "\(homePath)/Library/Mail",
            "\(homePath)/Library/Messages"
        ]
        var checkedAny = false
        for path in probePaths where fm.fileExists(atPath: path) {
            checkedAny = true
            if (try? fm.contentsOfDirectory(atPath: path)) != nil {
                return true
            }
        }
        if !checkedAny {
            return fm.isReadableFile(atPath: "\(homePath)/Library/Preferences")
        }
        return false
    }

    static func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    static func revealInFinder(path: String) {
        let url = URL(fileURLWithPath: path)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
