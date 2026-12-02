import Foundation
import SwiftUI

// MARK: - App Manager Models

struct AppAssociatedFile: Identifiable, Hashable, Codable {
    let id: UUID
    let path: String
    let locationLabel: String
    let sizeBytes: Int64
    var isSelected: Bool

    init(id: UUID = UUID(), path: String, locationLabel: String, sizeBytes: Int64, isSelected: Bool = true) {
        self.id = id
        self.path = path
        self.locationLabel = locationLabel
        self.sizeBytes = sizeBytes
        self.isSelected = isSelected
    }

    var fileName: String {
        URL(fileURLWithPath: path).lastPathComponent
    }
}

struct InstalledApp: Identifiable, Hashable, Codable {
    let id: UUID
    let name: String
    let bundleIdentifier: String?
    let version: String?
    let appPath: String
    let bundleSizeBytes: Int64
    let lastUsedDate: Date?
    var associatedFiles: [AppAssociatedFile]
    var includeAppBundle: Bool = true

    init(
        id: UUID = UUID(),
        name: String,
        bundleIdentifier: String?,
        version: String?,
        appPath: String,
        bundleSizeBytes: Int64,
        lastUsedDate: Date?,
        associatedFiles: [AppAssociatedFile]
    ) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.version = version
        self.appPath = appPath
        self.bundleSizeBytes = bundleSizeBytes
        self.lastUsedDate = lastUsedDate
        self.associatedFiles = associatedFiles
    }

    var associatedSizeBytes: Int64 {
        associatedFiles.reduce(0) { $0 + $1.sizeBytes }
    }

    var totalSizeBytes: Int64 {
        bundleSizeBytes + associatedSizeBytes
    }

    var selectedRemovalBytes: Int64 {
        (includeAppBundle ? bundleSizeBytes : 0)
            + associatedFiles.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    var daysUnused: Int? {
        SpotlightHelper.daysSince(lastUsedDate)
    }
}

enum AppSortOption: String, CaseIterable, Identifiable {
    case largest = "Nặng nhất"
    case leastUsed = "Lâu chưa mở"
    case name = "Tên A-Z"

    var id: String { rawValue }
}

// MARK: - Space Lens Models

struct SpaceNode: Identifiable, Hashable {
    let id: UUID
    let name: String
    let path: String
    let sizeBytes: Int64
    let isDirectory: Bool
    let isProtected: Bool

    init(id: UUID = UUID(), name: String, path: String, sizeBytes: Int64, isDirectory: Bool, isProtected: Bool) {
        self.id = id
        self.name = name
        self.path = path
        self.sizeBytes = sizeBytes
        self.isDirectory = isDirectory
        self.isProtected = isProtected
    }
}

// MARK: - Large & Unused Models

enum LargeFileKind: String, CaseIterable, Identifiable, Codable {
    case all = "Tất cả"
    case video = "Video"
    case diskImage = "Disk Images"
    case archive = "Archives"
    case document = "Documents"
    case other = "Khác"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .all: return "doc.on.doc"
        case .video: return "film"
        case .diskImage: return "opticaldiscdrive"
        case .archive: return "archivebox"
        case .document: return "doc.richtext"
        case .other: return "doc"
        }
    }

    static func classify(extension ext: String) -> LargeFileKind {
        switch ext.lowercased() {
        case "mp4", "mov", "mkv", "avi", "webm", "m4v":
            return .video
        case "dmg", "iso", "img", "pkg", "ipsw", "ova", "vmdk", "qcow2":
            return .diskImage
        case "zip", "tar", "gz", "tgz", "bz2", "xz", "7z", "rar", "zst":
            return .archive
        case "pdf", "docx", "pptx", "xlsx", "key", "pages", "numbers", "psd", "ai", "fig", "sketch":
            return .document
        default:
            return .other
        }
    }
}

struct LargeFileItem: Identifiable, Hashable, Codable {
    let id: UUID
    let name: String
    let path: String
    let sizeBytes: Int64
    let kind: LargeFileKind
    let lastUsedDate: Date?
    var isSelected: Bool = false

    init(
        id: UUID = UUID(),
        name: String,
        path: String,
        sizeBytes: Int64,
        kind: LargeFileKind,
        lastUsedDate: Date?,
        isSelected: Bool = false
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.sizeBytes = sizeBytes
        self.kind = kind
        self.lastUsedDate = lastUsedDate
        self.isSelected = isSelected
    }

    var daysUnused: Int? {
        SpotlightHelper.daysSince(lastUsedDate)
    }
}
