import AppKit
import SwiftUI

struct SpaceLensView: View {
    @Bindable var state: AppState

    private var totalCurrentBytes: Int64 {
        state.spaceLensNodes.reduce(0) { $0 + $1.sizeBytes }
    }

    private var maxNodeBytes: Int64 {
        state.spaceLensNodes.first?.sizeBytes ?? 1
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 10) {
                            Text("Space Lens")
                                .font(.title.weight(.bold))
                            if let scannedAt = state.spaceLensSnapshot?.scannedAt {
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
                        Text("Khám phá và quản lý dung lượng các thư mục trên máy.")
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
                        .fixedSize()
                    } else {
                        VStack(alignment: .trailing, spacing: 4) {
                            if state.spaceLensSnapshot != nil {
                                Menu {
                                    if state.spaceLensCollapsedDirtyCount > 0 {
                                        Button("Cập nhật \(state.spaceLensCollapsedDirtyCount) nhánh có thay đổi") {
                                            state.refreshSpaceLensDirtyBranches()
                                        }
                                        Divider()
                                    }
                                    Button("Quét lại thư mục hiện tại") {
                                        state.rescanSpaceLensCurrentFolder()
                                    }
                                    Button("Quét lại toàn bộ từ gốc") {
                                        state.scanSpaceLensFull(at: state.spaceLensSnapshot?.rootPath ?? state.spaceLensCurrentPath)
                                    }
                                } label: {
                                    Label("Quét lại", systemImage: "arrow.clockwise")
                                } primaryAction: {
                                    if state.spaceLensCollapsedDirtyCount > 0 {
                                        state.refreshSpaceLensDirtyBranches()
                                    } else {
                                        state.rescanSpaceLensCurrentFolder()
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .fixedSize()
                            } else {
                                Button {
                                    state.scanSpaceLensFull(at: state.spaceLensCurrentPath)
                                } label: {
                                    Label("Quét ngay", systemImage: "arrow.clockwise")
                                }
                                .buttonStyle(.borderedProminent)
                                .fixedSize()
                            }

                            if state.spaceLensCollapsedDirtyCount > 0 {
                                Button {
                                    state.refreshSpaceLensDirtyBranches()
                                } label: {
                                    Text("Có \(state.spaceLensCollapsedDirtyCount) nhánh vừa thay đổi")
                                        .font(.caption)
                                        .foregroundStyle(.orange)
                                }
                                .buttonStyle(.plain)
                                .help("Nhấn để chỉ quét lại các nhánh có thay đổi")
                            }
                        }
                    }
                }

                // Quick Jump & Path Navigation Bar
                HStack(spacing: 8) {
                    Button {
                        state.navigateSpaceLensUp()
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .buttonStyle(.bordered)
                    .disabled(!state.canNavigateSpaceLensUp || state.isScanning)
                    .help("Lên thư mục cha")

                    Text(state.spaceLensCurrentPath)
                        .font(.system(size: 12, design: .monospaced))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.background, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.primary.opacity(0.1)))
                        .lineLimit(1)
                        .truncationMode(.head)

                    Spacer()

                    Group {
                        quickJumpButton("Home", path: FileManager.default.homeDirectoryForCurrentUser.path)
                        quickJumpButton("Library", path: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library").path)
                        quickJumpButton("Development", path: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Development").path)
                        quickJumpButton("Downloads", path: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads").path)
                    }

                    Button {
                        chooseCustomFolder()
                    } label: {
                        Label("Chọn...", systemImage: "folder.badge.plus")
                    }
                    .buttonStyle(.bordered)
                    .disabled(state.isScanning)
                }
            }
            .padding(20)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            // Content
            if state.isScanning && state.spaceLensNodes.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    Text(state.scanProgressText.isEmpty ? "Đang đo dung lượng..." : state.scanProgressText)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if state.spaceLensNodes.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "chart.pie")
                        .font(.system(size: 44))
                        .foregroundStyle(.secondary)
                    Text("Chưa quét thư mục này")
                        .font(.title3.weight(.semibold))
                    Text("Nhấn \"Quét thư mục này\" để xem toàn bộ thư mục và file chiếm nhiều dung lượng nhất.")
                        .foregroundStyle(.secondary)
                    Button("Quét Home (~) ngay") {
                        state.scanSpaceLensFull(at: state.spaceLensCurrentPath)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(state.spaceLensNodes) { node in
                        SpaceNodeRow(
                            node: node,
                            totalParentBytes: max(1, totalCurrentBytes),
                            maxSiblingBytes: max(1, maxNodeBytes),
                            onOpen: {
                                if node.isDirectory {
                                    state.openSpaceLensPath(node.path)
                                } else {
                                    QuickLookCoordinator.shared.preview(path: node.path)
                                }
                            },
                            onTrash: {
                                state.pendingSpaceLensTrashNode = node
                                state.showSpaceLensTrashConfirm = true
                            }
                        )
                    }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
            }

            Divider()

            // Footer summary
            HStack {
                Text("\(state.spaceLensNodes.count) mục trong thư mục hiện tại")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Tổng đo được: \(totalCurrentBytes.formattedByteCount)")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(.bar)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .confirmationDialog(
            "Chuyển \"\(state.pendingSpaceLensTrashNode?.name ?? "")\" vào Thùng rác?",
            isPresented: $state.showSpaceLensTrashConfirm,
            titleVisibility: .visible
        ) {
            if let node = state.pendingSpaceLensTrashNode {
                Button("Move to Trash (\(node.sizeBytes.formattedByteCount))", role: .destructive) {
                    Task { await state.trashSpaceLensNode(node) }
                }
            }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("Mục này sẽ được chuyển an toàn vào Thùng rác để bạn có thể khôi phục nếu cần.")
        }
    }

    private func quickJumpButton(_ title: String, path: String) -> some View {
        Button(title) {
            state.openSpaceLensPath(path)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .disabled(state.isScanning || !FileManager.default.fileExists(atPath: path))
    }

    private func chooseCustomFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Quét thư mục này"
        if panel.runModal() == .OK, let url = panel.url {
            state.openSpaceLensPath(url.path)
        }
    }
}

private struct SpaceNodeRow: View {
    let node: SpaceNode
    let totalParentBytes: Int64
    let maxSiblingBytes: Int64
    let onOpen: () -> Void
    let onTrash: () -> Void

    private var sharePercent: Double {
        Double(node.sizeBytes) / Double(totalParentBytes) * 100.0
    }

    private var barRatio: Double {
        min(1.0, max(0.02, Double(node.sizeBytes) / Double(maxSiblingBytes)))
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: node.isDirectory ? "folder.fill" : "doc.fill")
                .font(.title3)
                .foregroundStyle(node.isDirectory ? (node.name.hasPrefix(".") ? .purple : .blue) : .secondary)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(node.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    if node.name.hasPrefix(".") {
                        Text("Hidden")
                            .font(.system(size: 9, weight: .semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.purple.opacity(0.15), in: Capsule())
                            .foregroundStyle(.purple)
                    }
                    if node.isProtected {
                        Label("Protected", systemImage: "lock.fill")
                            .font(.system(size: 9, weight: .semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.15), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.secondary.opacity(0.14))
                        RoundedRectangle(cornerRadius: 3)
                            .fill((node.name.hasPrefix(".") ? Color.purple : Color.blue).gradient)
                            .frame(width: geo.size.width * barRatio)
                    }
                }
                .frame(height: 6)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 1) {
                Text(node.sizeBytes.formattedByteCount)
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                Text(String(format: "%.1f%%", sharePercent))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .frame(minWidth: 78, alignment: .trailing)

            HStack(spacing: 4) {
                if node.isDirectory {
                    Button(action: onOpen) {
                        Image(systemName: "chevron.right")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .help("Mở thư mục")
                } else {
                    Button(action: onOpen) {
                        Image(systemName: "eye")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .help("Xem trước (Quick Look)")
                }

                Button {
                    SafetyGuard.revealInFinder(path: node.path)
                } label: {
                    Image(systemName: "folder")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help("Mở trong Finder")

                Button(role: .destructive, action: onTrash) {
                    Image(systemName: "trash")
                        .foregroundStyle(node.isProtected ? Color.secondary.opacity(0.35) : Color.red)
                }
                .buttonStyle(.borderless)
                .disabled(node.isProtected)
                .help(node.isProtected ? "Được bảo vệ bởi SafetyGuard" : "Chuyển vào Thùng rác")
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: onOpen)
    }
}
