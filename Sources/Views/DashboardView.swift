import SwiftUI

struct DashboardView: View {
    @Bindable var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Top Header + Smart Scan CTA
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Tổng quan hệ thống")
                            .font(.largeTitle.weight(.bold))
                        Text("Quét nhanh toàn bộ cache hệ thống, thư mục ẩn và rác lập trình viên.")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    if state.isScanning {
                        Button(role: .destructive) {
                            state.cancelScan()
                        } label: {
                            Label("Huỷ quét", systemImage: "stop.fill")
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                    } else {
                        Button {
                            state.runSmartScan()
                        } label: {
                            Label("Smart Scan", systemImage: "sparkles")
                                .font(.headline)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                }

                // Full Disk Access Banner
                if !state.hasFullDiskAccess {
                    HStack(spacing: 12) {
                        Image(systemName: "lock.shield.fill")
                            .font(.title2)
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Chưa cấp quyền Full Disk Access")
                                .font(.headline)
                            Text("Cấp quyền để Maclean quét đầy đủ ~/Library, Safari/Mail caches và Thùng rác.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Mở System Settings") {
                            SafetyGuard.openFullDiskAccessSettings()
                        }
                        .buttonStyle(.bordered)
                        Button {
                            state.refreshSystemStatus()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.bordered)
                        .help("Kiểm tra lại quyền")
                    }
                    .padding(14)
                    .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.orange.opacity(0.3), lineWidth: 1)
                    )
                }

                // Scan Progress Indicator
                if state.isScanning {
                    HStack(spacing: 12) {
                        ProgressView()
                            .controlSize(.small)
                        Text(state.scanProgressText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(12)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                // Disk Overview Card
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Label("Dung lượng ổ đĩa Macintosh HD", systemImage: "internaldrive.fill")
                            .font(.headline)
                        Spacer()
                        Text("\(state.diskInfo.usedBytes.formattedByteCount) / \(state.diskInfo.totalBytes.formattedByteCount)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    GeometryReader { geo in
                        let width = geo.size.width
                        let usedWidth = max(4, width * state.diskInfo.usedRatio)
                        let reclaimRatio = state.diskInfo.totalBytes > 0
                            ? min(state.diskInfo.usedRatio, Double(state.totalReclaimableBytes) / Double(state.diskInfo.totalBytes))
                            : 0
                        let reclaimWidth = width * reclaimRatio

                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.secondary.opacity(0.15))
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.blue.gradient)
                                .frame(width: usedWidth)
                            if reclaimWidth > 2 {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.green.gradient)
                                    .frame(width: reclaimWidth)
                                    .offset(x: max(0, usedWidth - reclaimWidth))
                            }
                        }
                    }
                    .frame(height: 18)

                    HStack(spacing: 24) {
                        LegendItem(color: .blue, title: "Đã sử dụng", value: state.diskInfo.usedBytes.formattedByteCount)
                        LegendItem(color: .green, title: "Có thể giải phóng", value: state.totalReclaimableBytes.formattedByteCount)
                        LegendItem(
                            color: .secondary.opacity(0.4),
                            title: state.diskInfo.purgeableBytes > 1_000_000_000
                                ? "Khả dụng (gồm \(state.diskInfo.purgeableBytes.formattedByteCount) purgeable)"
                                : "Khả dụng",
                            value: state.diskInfo.displayAvailableBytes.formattedByteCount
                        )
                        Spacer()
                        if state.totalSelectedSafeBytes > 0 && !state.isScanning {
                            Button {
                                state.showSmartCleanConfirm = true
                            } label: {
                                Label("Dọn nhanh \(state.totalSelectedSafeBytes.formattedByteCount)", systemImage: "trash")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)
                            .disabled(state.isCleaning)
                        }
                    }
                }
                .padding(18)
                .background(.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )

                // Summary Cards Grid
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                    SummaryCard(
                        icon: "sparkles",
                        color: .blue,
                        title: "System Junk",
                        value: state.totalSystemBytes > 0 ? state.totalSystemBytes.formattedByteCount : "Chưa quét",
                        subtitle: "\(state.systemItems.count) mục phát hiện"
                    ) {
                        state.selectedSection = .systemJunk
                    }

                    SummaryCard(
                        icon: "hammer.fill",
                        color: .purple,
                        title: "Dev & Tools",
                        value: state.totalDevBytes > 0 ? state.totalDevBytes.formattedByteCount : "Chưa quét",
                        subtitle: "\(state.devItems.count) mục phát hiện"
                    ) {
                        state.selectedSection = .devCleaner
                    }

                    SummaryCard(
                        icon: "checkmark.seal.fill",
                        color: .green,
                        title: "Tổng đã giải phóng",
                        value: state.totalFreedAllTime.formattedByteCount,
                        subtitle: "\(state.cleanupHistory.count) lần dọn dẹp"
                    ) {}
                }

                // Recent History
                if !state.cleanupHistory.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Lịch sử dọn dẹp gần đây")
                            .font(.headline)
                        VStack(spacing: 0) {
                            ForEach(state.cleanupHistory.prefix(5)) { record in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(record.summary)
                                            .font(.subheadline.weight(.medium))
                                            .lineLimit(1)
                                        Text("\(record.itemCount) mục • \(record.date.formatted(date: .abbreviated, time: .shortened))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text("+\(record.freedBytes.formattedByteCount)")
                                        .font(.subheadline.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(.green)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                if record.id != state.cleanupHistory.prefix(5).last?.id {
                                    Divider()
                                }
                            }
                        }
                        .background(.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                        )
                    }
                }
            }
            .padding(24)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .confirmationDialog(
            "Chuyển các mục đã chọn vào Thùng rác?",
            isPresented: $state.showSmartCleanConfirm,
            titleVisibility: .visible
        ) {
            Button("Move to Trash (\(state.totalSelectedSafeBytes.formattedByteCount))", role: .destructive) {
                Task { await state.cleanAllSmartSelected() }
            }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("Các file sẽ được chuyển an toàn vào Thùng rác (có thể khôi phục lại). Docker prune sẽ chỉ xoá build cache & dangling images.")
        }
    }
}

private struct LegendItem: View {
    let color: Color
    let title: String
    let value: String

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 9, height: 9)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.caption.weight(.semibold).monospacedDigit())
            }
        }
    }
}

private struct SummaryCard: View {
    let icon: String
    let color: Color
    let title: String
    let value: String
    let subtitle: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: icon)
                        .font(.title3)
                        .foregroundStyle(color)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.title2.weight(.bold).monospacedDigit())
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
