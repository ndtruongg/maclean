import AppKit
import SwiftUI

struct AppManagerView: View {
    @Bindable var state: AppState

    private var filteredApps: [InstalledApp] {
        let base = state.installedApps.filter { app in
            let matchesSearch = state.appSearchText.isEmpty
                || app.name.localizedCaseInsensitiveContains(state.appSearchText)
                || (app.bundleIdentifier?.localizedCaseInsensitiveContains(state.appSearchText) ?? false)
            let matchesUnused = !state.onlyUnusedApps || (app.daysUnused ?? 0) >= 60
            return matchesSearch && matchesUnused
        }

        switch state.appSortOption {
        case .largest:
            return base.sorted { $0.totalSizeBytes > $1.totalSizeBytes }
        case .leastUsed:
            return base.sorted { ($0.daysUnused ?? -1) > ($1.daysUnused ?? -1) }
        case .name:
            return base.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    private var selectedApp: InstalledApp? {
        guard let id = state.selectedAppID else { return nil }
        return state.installedApps.first(where: { $0.id == id })
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top Header
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 10) {
                            Text("App Manager & Deep Uninstaller")
                                .font(.title.weight(.bold))
                            if let scannedAt = state.appsScannedAt {
                                Label(
                                    "Cache: \(scannedAt.formatted(date: .abbreviated, time: .shortened))",
                                    systemImage: "clock.arrow.circlepath"
                                )
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.secondary.opacity(0.14), in: Capsule())
                                .foregroundStyle(.secondary)
                            }
                        }
                        Text("Quản lý ứng dụng đã cài, tính dung lượng thực tế kèm file liên kết trong ~/Library và phát hiện app lâu chưa mở.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    if state.isScanning {
                        Button(role: .destructive) {
                            state.cancelScan()
                        } label: {
                            Label("Huỷ", systemImage: "stop.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                    } else {
                        Button {
                            state.scanInstalledApps()
                        } label: {
                            Label(state.installedApps.isEmpty ? "Quét ứng dụng" : "Quét lại", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }

                HStack(spacing: 12) {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("Tìm ứng dụng hoặc Bundle ID...", text: $state.appSearchText)
                            .textFieldStyle(.plain)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.1)))
                    .frame(maxWidth: 300)

                    HStack(spacing: 6) {
                        Text("Sắp xếp")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize()
                        Picker("", selection: $state.appSortOption) {
                            ForEach(AppSortOption.allCases) { opt in
                                Text(opt.rawValue).tag(opt)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .fixedSize()
                    }

                    Toggle("Lâu chưa mở (>60 ngày)", isOn: $state.onlyUnusedApps)
                        .toggleStyle(.checkbox)

                    Spacer()

                    if !state.installedApps.isEmpty {
                        let total = state.installedApps.reduce(0) { $0 + $1.totalSizeBytes }
                        Text("\(state.installedApps.count) app • \(total.formattedByteCount)")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(20)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            // Body
            if state.isScanning && state.installedApps.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    Text(state.scanProgressText.isEmpty ? "Đang quét ứng dụng..." : state.scanProgressText)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if state.installedApps.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 44))
                        .foregroundStyle(.secondary)
                    Text("Chưa quét danh sách ứng dụng")
                        .font(.title3.weight(.semibold))
                    Text("Nhấn \"Quét ứng dụng\" để thống kê dung lượng thực tế và các file liên kết của từng ứng dụng.")
                        .foregroundStyle(.secondary)
                    Button("Quét ứng dụng ngay") {
                        state.scanInstalledApps()
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    // Left: Installed Apps List
                    Group {
                        if filteredApps.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "line.3.horizontal.decrease.circle")
                                    .font(.system(size: 34))
                                    .foregroundStyle(.secondary)
                                Text("Không có ứng dụng khớp bộ lọc")
                                    .font(.headline)
                                Button("Xoá bộ lọc") {
                                    state.appSearchText = ""
                                    state.onlyUnusedApps = false
                                }
                                .buttonStyle(.bordered)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            List(filteredApps, selection: $state.selectedAppID) { app in
                                AppRowView(app: app)
                                    .tag(app.id)
                            }
                            .listStyle(.inset(alternatesRowBackgrounds: true))
                        }
                    }
                    .frame(width: 370)
                    .frame(maxHeight: .infinity)

                    Divider()

                    // Right: Deep Uninstaller Detail Pane
                    if let app = selectedApp {
                        AppDetailInspectorView(state: state, app: app)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "hand.point.left")
                                .font(.system(size: 36))
                                .foregroundStyle(.secondary)
                            Text("Chọn một ứng dụng bên trái")
                                .font(.headline)
                            Text("Xem chi tiết các file dữ liệu đi kèm trong ~/Library để gỡ sạch hoàn toàn.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 300)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct AppRowView: View {
    let app: InstalledApp

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.appPath))
                .resizable()
                .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(app.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    if let days = app.daysUnused, days >= 60 {
                        Text("\(days) ngày")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.16), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                }
                HStack(spacing: 6) {
                    if let version = app.version {
                        Text("v\(version)")
                    }
                    Text("• \(app.associatedFiles.count) file đi kèm")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(app.totalSizeBytes.formattedByteCount)
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                if app.associatedSizeBytes > 0 {
                    Text("+\(app.associatedSizeBytes.formattedByteCount) data")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

private struct AppDetailInspectorView: View {
    @Bindable var state: AppState
    let app: InstalledApp

    var body: some View {
        VStack(spacing: 0) {
            // App Hero Header
            HStack(spacing: 14) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.appPath))
                    .resizable()
                    .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 3) {
                    Text(app.name)
                        .font(.title2.weight(.bold))
                    if let bid = app.bundleIdentifier {
                        Text(bid)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 10) {
                        if let lastUsed = app.lastUsedDate {
                            Text("Mở gần nhất: \(lastUsed.formatted(date: .abbreviated, time: .omitted))")
                        } else {
                            Text("Chưa có dữ liệu ngày mở")
                        }
                        if let days = app.daysUnused, days > 0 {
                            Text("(\(days) ngày trước)")
                                .foregroundStyle(days >= 60 ? .orange : .secondary)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    SafetyGuard.revealInFinder(path: app.appPath)
                } label: {
                    Label("Finder", systemImage: "folder")
                }
                .buttonStyle(.bordered)
            }
            .padding(16)

            Divider()

            // Checkable File Tree
            List {
                Section("Ứng dụng chính") {
                    HStack(spacing: 10) {
                        Button {
                            state.toggleAppBundleInclude(appID: app.id)
                        } label: {
                            Image(systemName: app.includeAppBundle ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(app.includeAppBundle ? Color.accentColor : .secondary)
                        }
                        .buttonStyle(.plain)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(app.name).app")
                                .font(.system(size: 13, weight: .semibold))
                            Text(app.appPath)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        Text(app.bundleSizeBytes.formattedByteCount)
                            .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    }
                    .padding(.vertical, 2)
                }

                Section("File liên kết trong ~/Library (\(app.associatedFiles.count) mục • \(app.associatedSizeBytes.formattedByteCount))") {
                    if app.associatedFiles.isEmpty {
                        Text("Không phát hiện file dữ liệu phụ nào trong ~/Library.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(app.associatedFiles) { file in
                            HStack(spacing: 10) {
                                Button {
                                    state.toggleAppAssociatedFile(appID: app.id, fileID: file.id)
                                } label: {
                                    Image(systemName: file.isSelected ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(file.isSelected ? Color.accentColor : .secondary)
                                }
                                .buttonStyle(.plain)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(file.fileName)
                                            .font(.system(size: 12, weight: .medium))
                                            .lineLimit(1)
                                        Text(file.locationLabel)
                                            .font(.system(size: 10, weight: .medium))
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Color.secondary.opacity(0.15), in: Capsule())
                                            .foregroundStyle(.secondary)
                                    }
                                    Text(file.path)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer()
                                Text(file.sizeBytes.formattedByteCount)
                                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                Button {
                                    SafetyGuard.revealInFinder(path: file.path)
                                } label: {
                                    Image(systemName: "folder")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.borderless)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .listStyle(.inset(alternatesRowBackgrounds: true))

            Divider()

            // Uninstall Action Bar
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Gỡ sạch (Move to Trash)")
                        .font(.subheadline.weight(.medium))
                    Text("Bạn có thể bỏ tick file Preferences nếu chỉ muốn xoá cache.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(app.selectedRemovalBytes.formattedByteCount)
                    .font(.title3.weight(.bold).monospacedDigit())
                    .padding(.trailing, 8)
                Button(role: .destructive) {
                    state.showAppUninstallConfirm = true
                } label: {
                    Label("Gỡ ứng dụng", systemImage: "trash")
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.large)
                .disabled(app.selectedRemovalBytes == 0 || state.isCleaning)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.bar)
        }
        .confirmationDialog(
            "Gỡ bỏ \"\(app.name)\" vào Thùng rác?",
            isPresented: $state.showAppUninstallConfirm,
            titleVisibility: .visible
        ) {
            Button("Move to Trash (\(app.selectedRemovalBytes.formattedByteCount))", role: .destructive) {
                Task { await state.uninstallSelectedApp() }
            }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("Ứng dụng và các file liên kết đang được tick sẽ được chuyển vào Thùng rác (có thể khôi phục lại).")
        }
    }
}
