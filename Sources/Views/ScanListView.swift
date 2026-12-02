import SwiftUI

struct ScanListView: View {
    @Bindable var state: AppState
    let title: String
    let subtitle: String
    let isDev: Bool

    private var allItems: [ScanItem] {
        isDev ? state.devItems : state.systemItems
    }

    private var filteredItems: [ScanItem] {
        allItems.filter { item in
            let matchesRisk = state.selectedRiskFilter == nil || item.riskLevel == state.selectedRiskFilter
            let matchesSearch = state.searchText.isEmpty
                || item.name.localizedCaseInsensitiveContains(state.searchText)
                || item.path.localizedCaseInsensitiveContains(state.searchText)
                || item.detail.localizedCaseInsensitiveContains(state.searchText)
            return matchesRisk && matchesSearch
        }
    }

    private var groupedCategories: [(ScanCategory, [ScanItem])] {
        let grouped = Dictionary(grouping: filteredItems, by: \.category)
        return grouped
            .map { ($0.key, $0.value.sorted { $0.sizeBytes > $1.sizeBytes }) }
            .sorted { lhs, rhs in
                let lSum = lhs.1.reduce(0) { $0 + $1.sizeBytes }
                let rSum = rhs.1.reduce(0) { $0 + $1.sizeBytes }
                return lSum > rSum
            }
    }

    private var selectedItems: [ScanItem] {
        allItems.filter(\.isSelected)
    }

    private var selectedBytes: Int64 {
        selectedItems.reduce(0) { $0 + $1.sizeBytes }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 10) {
                            Text(title)
                                .font(.title.weight(.bold))
                            if let scannedAt = isDev ? state.devScannedAt : state.systemScannedAt {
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
                        Text(subtitle)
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
                            if isDev { state.scanDevTools() } else { state.scanSystemJunk() }
                        } label: {
                            Label(allItems.isEmpty ? "Bắt đầu quét" : "Quét lại", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }

                // Filter & Search bar
                HStack(spacing: 10) {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("Tìm theo tên hoặc đường dẫn...", text: $state.searchText)
                            .textFieldStyle(.plain)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.1)))
                    .frame(maxWidth: 320)

                    HStack(spacing: 6) {
                        Text("Rủi ro")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize()
                        Picker("", selection: $state.selectedRiskFilter) {
                            Text("Tất cả").tag(RiskLevel?.none)
                            ForEach(RiskLevel.allCases, id: \.self) { level in
                                Text(level.label).tag(RiskLevel?.some(level))
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .fixedSize()
                    }

                    Spacer()

                    Menu("Chọn nhanh") {
                        Button("Chỉ chọn Safe") { state.setSelection(isDev: isDev, onlySafe: true) }
                        Button("Chọn tất cả") { state.setSelection(isDev: isDev, selectAll: true) }
                        Button("Bỏ chọn tất cả") { state.setSelection(isDev: isDev, onlySafe: false) }
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
            }
            .padding(20)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            // Content Area
            if state.isScanning && allItems.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    Text(state.scanProgressText.isEmpty ? "Đang quét..." : state.scanProgressText)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if allItems.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: isDev ? "hammer" : "sparkles")
                        .font(.system(size: 44))
                        .foregroundStyle(.secondary)
                    Text("Chưa có dữ liệu quét")
                        .font(.title3.weight(.semibold))
                    Text("Nhấn \"Bắt đầu quét\" để Maclean kiểm tra các thư mục có thể tối ưu.")
                        .foregroundStyle(.secondary)
                    Button("Bắt đầu quét ngay") {
                        if isDev { state.scanDevTools() } else { state.scanSystemJunk() }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filteredItems.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: state.searchText.isEmpty ? "line.3.horizontal.decrease.circle" : "magnifyingglass")
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)
                    Text(state.searchText.isEmpty ? "Không có mục nào khớp bộ lọc" : "Không tìm thấy kết quả")
                        .font(.title3.weight(.semibold))
                    if let risk = state.selectedRiskFilter, state.searchText.isEmpty {
                        Text("Hiện không có mục nào ở mức rủi ro \"\(risk.label)\".")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Thử từ khoá khác hoặc xoá bộ lọc hiện tại.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Button("Xoá bộ lọc") {
                        state.searchText = ""
                        state.selectedRiskFilter = nil
                    }
                    .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(groupedCategories, id: \.0.id) { category, items in
                        Section {
                            ForEach(items) { item in
                                ScanItemRow(item: item) {
                                    state.toggleItem(id: item.id, isDev: isDev)
                                }
                            }
                        } header: {
                            HStack {
                                Label(category.rawValue, systemImage: category.icon)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Spacer()
                                let catBytes = items.reduce(0) { $0 + $1.sizeBytes }
                                Text("\(items.count) mục • \(catBytes.formattedByteCount)")
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
            }

            Divider()

            // Bottom Action Bar
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Đã chọn \(selectedItems.count) mục")
                        .font(.subheadline.weight(.medium))
                    Text("Mặc định chuyển an toàn vào Thùng rác (Trash)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(selectedBytes.formattedByteCount)
                    .font(.title3.weight(.bold).monospacedDigit())
                    .foregroundStyle(selectedBytes > 0 ? .primary : .secondary)
                    .padding(.trailing, 8)

                Button {
                    state.showCleanConfirm = true
                } label: {
                    if state.isCleaning {
                        ProgressView()
                            .controlSize(.small)
                            .padding(.horizontal, 12)
                    } else {
                        Label("Move to Trash", systemImage: "trash")
                            .padding(.horizontal, 8)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
                .controlSize(.large)
                .disabled(selectedItems.isEmpty || state.isCleaning || state.isScanning)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.bar)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .confirmationDialog(
            "Xác nhận dọn dẹp \(selectedItems.count) mục?",
            isPresented: $state.showCleanConfirm,
            titleVisibility: .visible
        ) {
            Button("Move to Trash (\(selectedBytes.formattedByteCount))", role: .destructive) {
                Task { await state.cleanSelected(isDev: isDev) }
            }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("Các file/thư mục sẽ được chuyển vào Thùng rác để bạn có thể khôi phục nếu cần.")
        }
    }
}

private struct ScanItemRow: View {
    let item: ScanItem
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: item.isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isSelected ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(item.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)

                    Text(item.riskLevel.label)
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(item.riskLevel.color.opacity(0.15), in: Capsule())
                        .foregroundStyle(item.riskLevel.color)
                }

                Text(item.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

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

            if item.actionType == .trashPath {
                Button {
                    SafetyGuard.revealInFinder(path: item.path)
                } label: {
                    Image(systemName: "folder")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help("Mở trong Finder")
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggle)
    }
}
