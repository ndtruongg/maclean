import Foundation
import SwiftUI

enum NavSection: String, CaseIterable, Identifiable {
    case dashboard = "Dashboard"
    case systemJunk = "System Junk"
    case devCleaner = "Dev & Tools"
    case spaceLens = "Space Lens"
    case appManager = "App Manager"
    case largeUnused = "Large & Unused"
    case settings = "Settings"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .dashboard: return "gauge.with.dots.needle.33percent"
        case .systemJunk: return "sparkles"
        case .devCleaner: return "hammer.fill"
        case .spaceLens: return "chart.pie.fill"
        case .appManager: return "square.grid.2x2.fill"
        case .largeUnused: return "doc.badge.clock.fill"
        case .settings: return "gearshape.fill"
        }
    }

    var subtitle: String {
        switch self {
        case .dashboard: return "Tổng quan & Smart Scan"
        case .systemJunk: return "Cache, Logs, Trash & Trình duyệt"
        case .devCleaner: return "Universal Cache, Dotfolders & Projects"
        case .spaceLens: return "Bản đồ dung lượng toàn bộ ổ đĩa"
        case .appManager: return "Ứng dụng đã cài & file tàn dư"
        case .largeUnused: return "File nặng & lâu chưa mở"
        case .settings: return "Cấu hình quét & vùng loại trừ"
        }
    }
}

enum RiskLevel: String, Codable, CaseIterable, Comparable {
    case safe
    case review
    case caution

    static func < (lhs: RiskLevel, rhs: RiskLevel) -> Bool {
        let order: [RiskLevel: Int] = [.safe: 0, .review: 1, .caution: 2]
        return (order[lhs] ?? 0) < (order[rhs] ?? 0)
    }

    var label: String {
        switch self {
        case .safe: return "Safe"
        case .review: return "Review"
        case .caution: return "Caution"
        }
    }

    var color: Color {
        switch self {
        case .safe: return .green
        case .review: return .orange
        case .caution: return .red
        }
    }

    var defaultSelected: Bool {
        self == .safe
    }
}

enum ScanCategory: String, Codable, CaseIterable, Identifiable {
    case userCaches = "User App Caches"
    case userLogs = "Logs & Crash Reports"
    case browserCaches = "Browser Caches"
    case trash = "Trash"
    case installers = "Old Installers (.dmg/.pkg)"
    case iosBackups = "iOS / iPadOS Backups"

    case universalDevCaches = "Universal Tool Caches"
    case hiddenDotfolders = "Hidden Tool Folders (~/.*)"
    case projectArtifacts = "Old Project Build Artifacts"
    case xcodeData = "Xcode & Simulators"
    case dockerData = "Docker Reclaimable"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .userCaches: return "internaldrive"
        case .userLogs: return "doc.text.magnifyingglass"
        case .browserCaches: return "globe"
        case .trash: return "trash"
        case .installers: return "opticaldiscdrive"
        case .iosBackups: return "iphone"
        case .universalDevCaches: return "cpu"
        case .hiddenDotfolders: return "folder.badge.gearshape"
        case .projectArtifacts: return "shippingbox"
        case .xcodeData: return "wrench.and.screwdriver"
        case .dockerData: return "cube.transparent"
        }
    }

    var isDevCategory: Bool {
        switch self {
        case .universalDevCaches, .hiddenDotfolders, .projectArtifacts, .xcodeData, .dockerData:
            return true
        default:
            return false
        }
    }
}

enum CleanupActionType: String, Codable, Hashable {
    case trashPath
    case dockerPrune
}

struct ScanItem: Identifiable, Hashable, Codable {
    let id: UUID
    let name: String
    let path: String
    let sizeBytes: Int64
    let category: ScanCategory
    let riskLevel: RiskLevel
    let detail: String
    let lastModified: Date?
    let actionType: CleanupActionType
    var isSelected: Bool

    init(
        id: UUID = UUID(),
        name: String,
        path: String,
        sizeBytes: Int64,
        category: ScanCategory,
        riskLevel: RiskLevel,
        detail: String,
        lastModified: Date? = nil,
        actionType: CleanupActionType = .trashPath,
        isSelected: Bool? = nil
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.sizeBytes = sizeBytes
        self.category = category
        self.riskLevel = riskLevel
        self.detail = detail
        self.lastModified = lastModified
        self.actionType = actionType
        self.isSelected = isSelected ?? riskLevel.defaultSelected
    }
}

struct DiskVolumeInfo {
    let totalBytes: Int64
    let availableBytes: Int64
    let importantAvailableBytes: Int64

    /// Matches macOS System Settings ("Available" = free + APFS purgeable space).
    var displayAvailableBytes: Int64 {
        importantAvailableBytes > 0 ? importantAvailableBytes : availableBytes
    }

    var purgeableBytes: Int64 {
        max(0, displayAvailableBytes - availableBytes)
    }

    /// Matches macOS System Settings ("Used" = total - importantAvailable).
    var usedBytes: Int64 {
        max(0, totalBytes - displayAvailableBytes)
    }

    var usedRatio: Double {
        guard totalBytes > 0 else { return 0 }
        return Double(usedBytes) / Double(totalBytes)
    }

    static let empty = DiskVolumeInfo(totalBytes: 0, availableBytes: 0, importantAvailableBytes: 0)
}

struct CleanupRecord: Identifiable, Codable {
    let id: UUID
    let date: Date
    let itemCount: Int
    let freedBytes: Int64
    let summary: String

    init(id: UUID = UUID(), date: Date = Date(), itemCount: Int, freedBytes: Int64, summary: String) {
        self.id = id
        self.date = date
        self.itemCount = itemCount
        self.freedBytes = freedBytes
        self.summary = summary
    }
}

struct CleanupResult {
    let succeededCount: Int
    let failedCount: Int
    let freedBytes: Int64
    let errors: [String]
}

extension Int64 {
    var formattedByteCount: String {
        ByteCountFormatter.string(fromByteCount: self, countStyle: .file)
    }
}
