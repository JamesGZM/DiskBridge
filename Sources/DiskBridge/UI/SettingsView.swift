import SwiftUI
import UserNotifications

struct BridgeSettingsView: View {
    @ObservedObject var model: BridgeModel
    @State private var directory = "Cache"
    @State private var savedRecently = false

    private var persistedDirectory: String {
        model.preferences.s("default_directory", "Cache")
    }

    private var directoryDirty: Bool {
        directory.trimmingCharacters(in: .whitespacesAndNewlines) != persistedDirectory
    }

    var body: some View {
        Form {
            Section("启动与挂载") {
                Toggle("登录时启动盘桥", isOn: Binding(
                    get: { model.preferences.b("login_start", true) },
                    set: { model.preference("login_start", $0) }
                ))
                Toggle("自动挂载已启用的应用", isOn: Binding(
                    get: { model.preferences.b("automatic", true) },
                    set: { model.preference("automatic", $0) }
                ))
            }

            Section {
                HStack(spacing: 10) {
                    TextField("默认目录前缀", text: $directory)
                    if savedRecently && !directoryDirty {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("保存") {
                            let trimmed = directory.trimmingCharacters(in: .whitespacesAndNewlines)
                            directory = trimmed
                            model.preference("default_directory", trimmed)
                            savedRecently = true
                        }
                        .disabled(!directoryDirty || directory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            } header: {
                Text("默认目录")
            } footer: {
                Text("外置盘内默认为「\(persistedDirectory)/应用名称」。")
            }

            Section {
                Toggle("迁移完成与异常通知", isOn: Binding(
                    get: { model.preferences.b("notifications") },
                    set: { enabled in
                        if model.previewMode {
                            model.preference("notifications", enabled)
                        } else if enabled {
                            guard Bundle.main.bundleIdentifier != nil else {
                                model.preference("notifications", true)
                                return
                            }
                            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { accepted, _ in
                                DispatchQueue.main.async {
                                    if accepted { model.preference("notifications", true) }
                                }
                            }
                        } else {
                            model.preference("notifications", false)
                        }
                    }
                ))
            } header: {
                Text("通知")
            } footer: {
                Text("仅在完成或异常时提醒。")
            }

            Section("完全磁盘访问权限") {
                HStack(spacing: 8) {
                    StatusDot(color: model.authorizationChecked ? (model.needsAuthorization ? .orange : .green) : .secondary, size: 8)
                    Text(model.authorizationChecked
                         ? (model.needsAuthorization ? "尚未授权" : "已授权")
                         : "检查中")
                    Spacer()
                    Button("前往设置", action: model.openAuthorization)
                    Button("重新检查", action: model.recheckAuthorization)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 470)
        .onAppear {
            directory = persistedDirectory
        }
        .onChange(of: persistedDirectory) { _, next in
            if !directoryDirty { directory = next }
        }
        .onChange(of: directory) { _, _ in
            if directoryDirty { savedRecently = false }
        }
    }
}
