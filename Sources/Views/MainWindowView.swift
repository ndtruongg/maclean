import AppKit
import SwiftUI

struct MainWindowView: View {
    @Bindable var state: AppState

    private var sidebarBrandIcon: NSImage? {
        if let url = Bundle.main.resourceURL?.appendingPathComponent("AppIcon.png"),
           FileManager.default.fileExists(atPath: url.path),
           let img = NSImage(contentsOf: url) {
            return img
        }
        if let url = Bundle.main.resourceURL?.appendingPathComponent("AppIcon.icns"),
           FileManager.default.fileExists(atPath: url.path),
           let img = NSImage(contentsOf: url) {
            return img
        }
        return NSApp.applicationIconImage
    }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                // Brand Header
                HStack(spacing: 10) {
                    if let icon = sidebarBrandIcon {
                        Image(nsImage: icon)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 38, height: 38)
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(LinearGradient(colors: [.blue, .cyan], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 34, height: 34)
                            Image(systemName: "sparkles")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.white)
                        }
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Maclean")
                            .font(.headline)
                        Text("Smart macOS Cleaner")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 10)

                List(NavSection.allCases, selection: $state.selectedSection) { section in
                    NavigationLink(value: section) {
                        HStack(spacing: 10) {
                            Image(systemName: section.icon)
                                .frame(width: 20)
                                .foregroundStyle(state.selectedSection == section ? .white : .accentColor)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(section.rawValue)
                                    .font(.system(size: 13, weight: .medium))
                                if section == .systemJunk && state.totalSystemBytes > 0 {
                                    Text(state.totalSystemBytes.formattedByteCount)
                                        .font(.caption2)
                                        .foregroundStyle(state.selectedSection == section ? .white.opacity(0.85) : .secondary)
                                } else if section == .devCleaner && state.totalDevBytes > 0 {
                                    Text(state.totalDevBytes.formattedByteCount)
                                        .font(.caption2)
                                        .foregroundStyle(state.selectedSection == section ? .white.opacity(0.85) : .secondary)
                                } else if section == .appManager && !state.installedApps.isEmpty {
                                    Text("\(state.installedApps.count) apps")
                                        .font(.caption2)
                                        .foregroundStyle(state.selectedSection == section ? .white.opacity(0.85) : .secondary)
                                } else if section == .largeUnused && !state.largeFiles.isEmpty {
                                    let bytes = state.largeFiles.reduce(0) { $0 + $1.sizeBytes }
                                    Text(bytes.formattedByteCount)
                                        .font(.caption2)
                                        .foregroundStyle(state.selectedSection == section ? .white.opacity(0.85) : .secondary)
                                }
                            }
                            Spacer()
                        }
                        .padding(.vertical, 3)
                    }
                }
                .listStyle(.sidebar)

                Divider()

                // Compact Disk Footer
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Ổ đĩa chính")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("Khả dụng \(state.diskInfo.displayAvailableBytes.formattedByteCount)")
                            .font(.caption.weight(.semibold))
                    }
                    ProgressView(value: state.diskInfo.usedRatio)
                        .tint(state.diskInfo.usedRatio > 0.85 ? .red : .blue)
                }
                .padding(12)
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 240, max: 280)
        } detail: {
            Group {
                switch state.selectedSection {
                case .dashboard:
                    DashboardView(state: state)
                case .systemJunk:
                    ScanListView(
                        state: state,
                        title: "System Junk",
                        subtitle: "Dọn cache ứng dụng, logs, trình duyệt, thùng rác và bộ cài đặt bỏ quên.",
                        isDev: false
                    )
                case .devCleaner:
                    ScanListView(
                        state: state,
                        title: "Dev & Tool Cleaner",
                        subtitle: "Quét tự động toàn bộ ~/.cache, thư mục ẩn ~/.*, build artifacts dự án, Xcode & Docker.",
                        isDev: true
                    )
                case .spaceLens:
                    SpaceLensView(state: state)
                case .appManager:
                    AppManagerView(state: state)
                case .largeUnused:
                    LargeUnusedView(state: state)
                case .settings:
                    SettingsView(state: state)
                }
            }
            .alert("Kết quả dọn dẹp", isPresented: $state.showCleanupResultAlert) {
                Button("Đóng", role: .cancel) {}
            } message: {
                if let res = state.lastCleanupResult {
                    let base = "Đã dọn thành công \(res.succeededCount) mục, giải phóng \(res.freedBytes.formattedByteCount)."
                    if res.failedCount > 0 {
                        Text("\(base)\nKhông thể dọn \(res.failedCount) mục:\n\(res.errors.prefix(3).joined(separator: "\n"))")
                    } else {
                        Text(base)
                    }
                }
            }
        }
    }
}
