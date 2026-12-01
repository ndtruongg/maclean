import AppKit
import SwiftUI

struct SettingsView: View {
    @Bindable var state: AppState

    var body: some View {
        Form {
            Section("Quyền hệ thống") {
                HStack {
                    Label(
                        state.hasFullDiskAccess ? "Đã cấp quyền Full Disk Access" : "Chưa cấp quyền Full Disk Access",
                        systemImage: state.hasFullDiskAccess ? "checkmark.shield.fill" : "exclamationmark.shield.fill"
                    )
                    .foregroundStyle(state.hasFullDiskAccess ? .green : .orange)
                    Spacer()
                    Button("Mở System Settings") {
                        SafetyGuard.openFullDiskAccessSettings()
                    }
                    Button("Kiểm tra lại") {
                        state.refreshSystemStatus()
                    }
                }
            }

            Section("Thư mục dự án (Quét node_modules, target, .venv, build...)") {
                Stepper("Đánh dấu dự án cũ sau: \(state.minArtifactAgeDays) ngày", value: $state.minArtifactAgeDays, in: 1...365)

                ForEach(state.projectRoots, id: \.self) { root in
                    HStack {
                        Text(root)
                            .font(.system(.body, design: .monospaced))
                        Spacer()
                        Button(role: .destructive) {
                            state.projectRoots.removeAll { $0 == root }
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                    }
                }

                HStack(spacing: 8) {
                    TextField("", text: $state.newProjectRoot, prompt: Text("Nhập đường dẫn (vd: ~/Workspace)"))
                        .textFieldStyle(.roundedBorder)
                        .labelsHidden()
                    Button("Chọn thư mục...") {
                        if let picked = pickFolder(prompt: "Thêm thư mục dự án") {
                            let display = abbreviateHome(picked)
                            if !state.projectRoots.contains(display) {
                                state.projectRoots.append(display)
                            }
                        }
                    }
                    Button("Thêm") {
                        let trimmed = state.newProjectRoot.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty, !state.projectRoots.contains(trimmed) else { return }
                        state.projectRoots.append(trimmed)
                        state.newProjectRoot = ""
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(state.newProjectRoot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            Section("Vùng loại trừ cá nhân (SafetyGuard sẽ luôn bỏ qua)") {
                if state.customExclusions.isEmpty {
                    Text("Chưa có đường dẫn loại trừ tuỳ chỉnh. Các vùng hệ thống quan trọng (/System, ~/.ssh, Keychains...) luôn được bảo vệ mặc định.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(state.customExclusions, id: \.self) { excl in
                        HStack {
                            Text(excl)
                                .font(.system(.body, design: .monospaced))
                            Spacer()
                            Button(role: .destructive) {
                                state.customExclusions.removeAll { $0 == excl }
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }

                HStack(spacing: 8) {
                    TextField("", text: $state.newExclusion, prompt: Text("Nhập đường dẫn cần bảo vệ (vd: ~/Development/important-app)"))
                        .textFieldStyle(.roundedBorder)
                        .labelsHidden()
                    Button("Chọn thư mục...") {
                        if let picked = pickFolder(prompt: "Thêm vào vùng bảo vệ") {
                            let display = abbreviateHome(picked)
                            if !state.customExclusions.contains(display) {
                                state.customExclusions.append(display)
                            }
                        }
                    }
                    Button("Thêm") {
                        let trimmed = state.newExclusion.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty, !state.customExclusions.contains(trimmed) else { return }
                        state.customExclusions.append(trimmed)
                        state.newExclusion = ""
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(state.newExclusion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
    }

    private func pickFolder(prompt: String) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = prompt
        return panel.runModal() == .OK ? panel.url?.path : nil
    }

    private func abbreviateHome(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }
}
