import SwiftUI
import AppKit

struct BridgeView: View {
    @ObservedObject var model: BridgeModel
    @State private var cleaningApp: BridgeApp?
    @State private var clearingCopy: Object?
    @State private var unmountingApps: [BridgeApp] = []
    @State private var unmountTitle = ""
    @State private var showTaskCleanup = false

    private var pageBinding: Binding<String> {
        Binding(
            get: { model.page },
            set: { model.selectPage($0) }
        )
    }

    private var currentTitle: String {
        switch model.page {
        case "migrated": return "已外置应用"
        case "applications": return "全部应用"
        case "storage": return "存储设备"
        case "space": return "空间与备份"
        case "tasks": return "后台任务"
        default: return "盘桥"
        }
    }

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            VStack(spacing: 0) {
                if !model.error.isEmpty || model.needsAuthorization {
                    InlineNoticeBanner(
                        icon: model.needsAuthorization ? "lock.shield.fill" : "exclamationmark.triangle.fill",
                        tint: .orange,
                        title: model.error.isEmpty ? "需要完全磁盘访问权限" : model.error,
                        actionTitle: model.needsAuthorization ? "前往授权" : nil,
                        action: model.needsAuthorization ? model.openAuthorization : nil,
                        dismiss: model.error.isEmpty ? nil : { model.error = "" }
                    )
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
                    .padding(.bottom, 6)
                }

                Group {
                    switch model.page {
                    case "migrated":
                        MigratedAppsView(
                            model: model,
                            onCleanupOriginal: { cleaningApp = $0 },
                            onRequestUnmount: { requestUnmount([$0], title: "安全卸载 \($0.name) 数据卷？") }
                        )
                    case "storage":
                        StorageDevicesView(
                            model: model,
                            onRequestUnmount: { apps, title in requestUnmount(apps, title: title) }
                        )
                    case "space":
                        SpaceCleanupView(
                            model: model,
                            onCleanupOriginal: { cleaningApp = $0 },
                            onCleanupRetained: { clearingCopy = $0 }
                        )
                    case "tasks":
                        TasksView(
                            model: model,
                            onRequestClearHistory: { showTaskCleanup = true }
                        )
                    default:
                        AppCatalogView(model: model)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let activeTask = model.primaryActiveTask, model.page != "tasks" {
                    Divider()
                    GlobalActivityBar(model: model, task: activeTask)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .background(AppleSurface.canvas)
            .animation(.easeInOut(duration: 0.2), value: model.primaryActiveTask?.id)
        }
        .navigationTitle(currentTitle)
        .frame(minWidth: 960, minHeight: 620)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if model.previewMode {
                    Text("预览数据")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(AppleSurface.subtleFill))
                }
                if model.loading || model.disksLoading {
                    ProgressView()
                        .controlSize(.small)
                }
                Button {
                    model.refresh(forceCatalog: true)
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
                .help("刷新列表与磁盘")
            }
        }
        .sheet(item: $model.flow) { flow in
            WorkflowSheet(model: model, flow: flow)
        }
        .sheet(item: $cleaningApp) { app in
            OriginalCleanupSheet(model: model, app: app)
        }
        .sheet(isPresented: Binding(
            get: { clearingCopy != nil },
            set: { if !$0 { clearingCopy = nil } }
        )) {
            if let copy = clearingCopy {
                RetainedCleanupSheet(model: model, copy: copy)
            }
        }
        .confirmationDialog("清理已结束的任务记录？", isPresented: $showTaskCleanup) {
            Button("清理已结束任务", role: .destructive) { model.clearTasks() }
        } message: {
            Text("仅移除已完成、失败或已停止的任务列表记录。进行中的任务、应用迁移配置、数据与备份均保留。")
        }
        .confirmationDialog(
            unmountTitle.isEmpty ? "安全卸载应用数据？" : unmountTitle,
            isPresented: Binding(
                get: { !unmountingApps.isEmpty },
                set: { if !$0 { unmountingApps = [] } }
            )
        ) {
            if unmountingApps.count == 1, let app = unmountingApps.first {
                Button("卸载 \(app.name) 数据卷") {
                    model.perform("unmount", app: app, values: ["confirmed": true])
                    unmountingApps = []
                }
            } else if unmountingApps.count > 1 {
                let targets = unmountingApps
                Button("安全卸载全部 \(targets.count) 个应用") {
                    model.unmountApps(targets)
                    unmountingApps = []
                }
            }
        } message: {
            Text("请先完全退出相关应用。卸载后原路径保持保护状态，可安全推出外置硬盘。")
        }
    }

    private func requestUnmount(_ apps: [BridgeApp], title: String) {
        unmountTitle = title
        unmountingApps = apps
    }

    private var sidebar: some View {
        List(selection: pageBinding) {
            Section("工作区") {
                sidebarItem(
                    tag: "migrated",
                    title: "已外置应用",
                    icon: "externaldrive.fill",
                    color: .blue,
                    badge: model.attentionApps.count,
                    badgeColor: .orange
                )
                sidebarItem(
                    tag: "applications",
                    title: "全部应用",
                    icon: "square.grid.2x2.fill",
                    color: .indigo
                )
            }

            Section("存储与空间") {
                sidebarItem(
                    tag: "storage",
                    title: "存储设备",
                    icon: "externaldrive.connected.to.line.below.fill",
                    color: .teal,
                    badge: model.disks.count,
                    badgeColor: .secondary
                )
                sidebarItem(
                    tag: "space",
                    title: "空间与备份",
                    icon: "archivebox.fill",
                    color: .orange,
                    badge: model.reclaimableItemCount,
                    badgeColor: model.reclaimableItemCount > 0 ? .orange : .secondary
                )
            }

            Section("活动") {
                HStack(spacing: 9) {
                    SettingsIconBadge(systemName: "arrow.triangle.2.circlepath", color: .gray, size: 22)
                    Text("后台任务")
                        .lineLimit(1)
                    Spacer()
                    if model.activeCount > 0 {
                        ProgressView()
                            .controlSize(.mini)
                        SidebarCountBadge(count: model.activeCount, color: .accentColor)
                    } else if model.attentionTaskCount > 0 {
                        SidebarCountBadge(count: model.attentionTaskCount, color: .orange)
                    }
                }
                .padding(.vertical, 2)
                .tag("tasks")
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 196, ideal: 214, max: 250)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                Divider()
                HStack(spacing: 10) {
                    Button(action: model.openSettings) {
                        HStack(spacing: 8) {
                            SettingsIconBadge(systemName: "gearshape.fill", color: .gray, size: 20)
                            Text("设置")
                                .font(.callout)
                        }
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    if model.authorizationChecked {
                        Button {
                            if model.needsAuthorization { model.openAuthorization() }
                            else { model.openSettings() }
                        } label: {
                            HStack(spacing: 5) {
                                StatusDot(color: model.needsAuthorization ? .orange : .green, size: 6)
                                Text(model.needsAuthorization ? "需授权" : "已就绪")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .help(model.needsAuthorization ? "点击前往系统设置授予完全磁盘访问权限" : "原生后台服务与磁盘权限正常")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
            }
        }
    }

    private func sidebarItem(
        tag: String,
        title: String,
        icon: String,
        color: Color,
        badge: Int = 0,
        badgeColor: Color = .secondary
    ) -> some View {
        HStack(spacing: 9) {
            SettingsIconBadge(systemName: icon, color: color, size: 22)
            Text(title)
                .lineLimit(1)
            Spacer()
            if badge > 0 {
                SidebarCountBadge(count: badge, color: badgeColor)
            }
        }
        .padding(.vertical, 2)
        .tag(tag)
    }
}

private struct GlobalActivityBar: View {
    @ObservedObject var model: BridgeModel
    let task: BridgeTask
    @State private var stoppingTaskID: String?

    private var isStopping: Bool { stoppingTaskID == task.id }

    private var summaryText: String {
        let appName = task.value.s("app_name")
        let stage = task.value.s("label")
        let countTotal = task.value.n("path_total")
        let countIndex = task.value.n("path_index")
        var parts: [String] = [task.title]
        if !appName.isEmpty { parts.append(appName) }
        if !stage.isEmpty && stage != task.title { parts.append(stage) }
        if countTotal > 1 { parts.append("\(countIndex)/\(countTotal)") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
                .controlSize(.small)

            Text(summaryText)
                .font(.callout.weight(.medium))
                .lineLimit(1)
                .truncationMode(.tail)

            if task.value.n("total") > 0 {
                let done = task.value.d("done"), total = task.value.d("total")
                ProgressView(value: min(done, total), total: total)
                    .frame(width: 120)
                Text(formattedBytes(task.value["done"]) + " / " + formattedBytes(task.value["total"]))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                if task.value.d("rate") > 0 {
                    Text(formattedBytes(task.value["rate"]) + "/秒")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            } else if !task.value.s("note").isEmpty {
                Text(task.value.s("note"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button("查看详情") {
                model.openTask(task.id)
            }
            .controlSize(.small)

            Button(isStopping ? "停止中…" : "安全停止") {
                stoppingTaskID = task.id
                model.send("cancel", ["task_id": task.id])
            }
            .controlSize(.small)
            .disabled(isStopping)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(AppleSurface.card)
    }
}
