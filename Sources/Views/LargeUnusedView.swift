import SwiftUI

struct LargeUnusedView: View {
    @Bindable var state: AppState

    private let sizeOptions: [Int] = [50, 100, 500, 1024]
    private let ageOptions: [(label: String, days: Int)] = [
        ("Tất cả thời gian", 0),
        ("> 30 ngày", 30),
        ("> 90 ngày", 90),
        ("> 180 ngày", 180),
        ("> 1 năm", 365)
    ]

    private var filteredFiles: [LargeFileItem] {
        state.largeFiles.filter { item in
            let matchesKind = state.largeFileKindFilter == .all || item.kind == state.largeFileKindFilter
            let matchesAge = state.largeFileMinAgeDays == 0 || (item.daysUnused ?? 0) >= state.largeFileMinAgeDays
            let matchesSearch = state.largeFileSearchText.isEmpty
                || item.name.localizedCaseInsensitiveContains(state.largeFileSearchText)
                || item.path.localizedCaseInsensitiveContains(state.largeFileSearchText)
            return matchesKind && matchesAge && matchesSearch
        }
    }

    private var selectedFiles: [LargeFileItem] {
        state.largeFiles.filter(\.isSelected)
    }

    private var selectedBytes: Int64 {
        selectedFiles.reduce(0) { $0 + $1.sizeBytes }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 10) {
                            Text("Large & Unused Files")
                                .font(.title.weight(.bold))
                            if let scannedAt = state.largeFilesScannedAt {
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
                        Text("Tìm các file cá nhân dung lượng lớn & lâu chưa mở trong Downloads, Desktop, Documents, Movies, Pictures.")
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
                            state.scanLargeUnusedFiles()
                        } label: {
                            Label(state.largeFiles.isEmpty ? "Quét file nặng" : "Quét lại", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }

                // Filters row
                HStack(spacing: 10) {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("Tìm tên file...", text: $state.largeFileSearchText)
                            .textFieldStyle(.plain)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.1)))
                    .frame(maxWidth: 230)

                    Picker("Ngưỡng", selection: $state.largeFileMinSizeMB) {
                        ForEach(sizeOptions, id: \.self) { mb in
                            Text(mb >= 1024 ? "> 1 GB" : "> \(mb) MB").tag(mb)
                        }
                    }
                    .frame(width: 115)

                    Picker("Chưa mở", selection: $state.largeFileMinAgeDays) {
                        ForEach(ageOptions, id: \.days) { opt in
                            Text(opt.label).tag(opt.days)
                        }
                    }
                    .frame(width: 155)

                    Picker("Loại", selection: $state.largeFileKindFilter) {
                        ForEach(LargeFileKind.allCases) { kind in
                            Text(kind.rawValue).tag(kind)
                        }
                    }
                    .frame(width: 130)

                    Spacer()
                }
            }
            .padding(20)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            // Content
            if state.isScanning && state.largeFiles.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    Text(state.scanProgressText.isEmpty ? "Đang quét file nặng..." : state.scanProgressText)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if state.largeFiles.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "doc.badge.clock")
                        .font(.system(size: 44))
                        .foregroundStyle(.secondary)
                    Text("Chưa quét file nặng & lâu chưa mở")
                        .font(.title3.weight(.semibold))
                    Text("Nhấn \"Quét file nặng\" để tìm các file lớn hơn \(state.largeFileMinSizeMB) MB và kiểm tra ngày mở gần nhất.")
                        .foregroundStyle(.secondary)
                    Button("Quét ngay") {
                        state.scanLargeUnusedFiles()
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filteredFiles.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)
                    Text("Không có file nào khớp bộ lọc")
                        .font(.title3.weight(.semibold))
                    Text("Thử giảm ngưỡng thời gian chưa mở hoặc đổi loại file.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Button("Xoá bộ lọc") {
                        state.largeFileSearchText = ""
                        state.largeFileMinAgeDays = 0
                        state.largeFileKindFilter = .all
                    }
                    .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(filteredFiles) { item in
                        LargeFileRow(item: item) {
                            state.toggleLargeFile(id: item.id)
                        }
                    }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
            }

            Divider()

            // Bottom Action Bar
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Đã chọn \(selectedFiles.count) / \(filteredFiles.count) file")
                        .font(.subheadline.weight(.medium))
                    Text("File cá nhân không tự động tick sẵn • Nhấn biểu tượng mắt để xem trước Quick Look")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(selectedBytes.formattedByteCount)
                    .font(.title3.weight(.bold).monospacedDigit())
                    .foregroundStyle(selectedBytes > 0 ? .primary : .secondary)
                    .padding(.trailing, 8)
                Button {
                    state.showLargeFilesCleanConfirm = true
                } label: {
                    Label("Move to Trash", systemImage: "trash")
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
                .controlSize(.large)
                .disabled(selectedFiles.isEmpty || state.isCleaning || state.isScanning)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.bar)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .confirmationDialog(
            "Chuyển \(selectedFiles.count) file đã chọn vào Thùng rác?",
            isPresented: $state.showLargeFilesCleanConfirm,
            titleVisibility: .visible
        ) {
            Button("Move to Trash (\(selectedBytes.formattedByteCount))", role: .destructive) {
                Task { await state.cleanSelectedLargeFiles() }
            }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("Các file sẽ được chuyển vào Thùng rác để bạn có thể khôi phục nếu cần.")
        }
    }
}

private struct LargeFileRow: View {
    let item: LargeFileItem
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: item.isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isSelected ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)

            Image(systemName: item.kind.icon)
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(item.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)

                    Text(item.kind.rawValue)
                        .font(.system(size: 10, weight: .medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Color.secondary.opacity(0.15), in: Capsule())
                        .foregroundStyle(.secondary)

                    if let days = item.daysUnused, days >= 30 {
                        Text("Chưa mở \(days) ngày")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.16), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                }

                Text(item.path)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Text(item.sizeBytes.formattedByteCount)
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                .frame(minWidth: 74, alignment: .trailing)

            Button {
                QuickLookCoordinator.shared.preview(path: item.path)
            } label: {
                Image(systemName: "eye")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("Xem trước (Quick Look)")

            Button {
                SafetyGuard.revealInFinder(path: item.path)
            } label: {
                Image(systemName: "folder")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("Mở trong Finder")
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggle)
    }
}
