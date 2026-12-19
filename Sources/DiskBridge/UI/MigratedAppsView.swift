import SwiftUI
import AppKit

struct MigratedAppsView: View {
    @ObservedObject var model: BridgeModel
    let onCleanupOriginal: (BridgeApp) -> Void
    let onRequestUnmount: (BridgeApp) -> Void

    private var selectedApp: BridgeApp? {
        if let id = model.managedSelection, let match = model.managedApps.first(where: { $0.id == id }) {
            return match
        }
        return model.managedApps.first
    }

    private var attentionItems: [BridgeApp] {
        model.managedApps.filter { $0.incomplete || $0.pending }
    }

    private var activeItems: [BridgeApp] {
        model.managedApps.filter(\.migrated)
    }

    var body: some View {
        if model.managedApps.isEmpty {
            emptyOnboardingView
        } else {
            HStack(spacing: 0) {
                sourceColumn
                    .frame(width: 268)
                Divider()
                detailColumn
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .onAppear {
                if model.managedSelection == nil {
                    model.managedSelection = model.managedApps.first?.id
                }
            }
            .onChange(of: model.managedApps.map(\.id)) { _, ids in
                if let current = model.managedSelection, !ids.contains(current) {
                    model.managedSelection = ids.first
                } else if model.managedSelection == nil {
                    model.managedSelection = ids.first
                }
            }
        }
    }

    private var sourceColumn: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                let mountedCount = activeItems.filter(\.mounted).count
                VStack(alignment: .leading, spacing: 2) {
                    Text("已外置")
                        .font(.headline)
                    Text(activeItems.isEmpty
                         ? "\(attentionItems.count) 项待处理"
                         : "\(mountedCount)/\(activeItems.count) 已挂载 · \(formattedBytes(model.totalExternalBytes))")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if activeItems.contains(where: { !$0.mounted }) {
                    SoftTintButton(title: "全部挂载") {
                        model.mountAll()
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if !attentionItems.isEmpty {
                        sourceGroup(title: "需处理", apps: attentionItems)
                    }
                    if !activeItems.isEmpty {
                        sourceGroup(title: "已迁移", apps: activeItems)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
            }

            Divider()

            HStack {
                Button {
                    model.selectPage("applications")
                } label: {
                    Label("迁移应用", systemImage: "plus")
                        .font(.callout.weight(.medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                Spacer()
                if model.reclaimableOriginalBackupBytes > 0 {
                    Button {
                        model.selectPage("space")
                    } label: {
                        Text("原件 \(formattedBytes(model.reclaimableOriginalBackupBytes))")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.orange)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .background(AppleSurface.sourceColumn)
    }

    private func sourceGroup(title: String, apps: [BridgeApp]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.bottom, 2)

            ForEach(apps) { app in
                let isSelected = selectedApp?.id == app.id
                Button {
                    model.managedSelection = app.id
                } label: {
                    HStack(spacing: 10) {
                        AppIconView(path: app.value.s("app_path"), size: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(app.name)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                if let bytes = app.bytesValue {
                                    Text(formattedBytes(bytes))
                                        .font(.caption)
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                            }
                            HStack(spacing: 5) {
                                if model.pendingAppIDs.contains(app.id) || app.busy {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    StatusDot(color: app.statusColor, size: 6)
                                }
                                Text(app.mountStatusText)
                                    .font(.caption)
                                    .foregroundStyle(app.pending || app.incomplete ? Color.orange : Color.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isSelected ? AppleSurface.selectionFill : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var detailColumn: some View {
        ScrollView {
            if let app = selectedApp {
                VStack(alignment: .leading, spacing: 20) {
                    appHeader(app)

                    if app.incomplete {
                        InlineNoticeBanner(
                            icon: "arrow.clockwise.circle.fill",
                            tint: .orange,
                            title: "上次任务中断，可按检查点继续",
                            actionTitle: "继续任务",
                            action: { model.beginFlow(app) }
                        )
                    } else if app.pending {
                        InlineNoticeBanner(
                            icon: "checkmark.shield.fill",
                            tint: .orange,
                            title: "等待验收",
                            detail: "打开应用确认旧记录与附件正常后，即可开启自动挂载。",
                            actionTitle: "完成验收",
                            action: { model.beginFlow(app) }
                        )
                    } else if !app.mounted && !app.statusCached && !app.busy && !app.value.s("availability_note").isEmpty {
                        InlineNoticeBanner(
                            icon: "externaldrive.badge.timemachine",
                            tint: .orange,
                            title: app.value.s("availability_note")
                        )
                    }

                    storagePathsSection(app)

                    if app.relocated {
                        automationSection(app)
                        spaceAndBackupSection(app)
                        maintenanceSection(app)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
                .frame(maxWidth: 680, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .background(AppleSurface.canvas)
    }

    private func appHeader(_ app: BridgeApp) -> some View {
        let isBusy = model.pendingAppIDs.contains(app.id) || app.busy
        let version = app.value.s("version")
        return HStack(alignment: .center, spacing: 14) {
            AppIconView(path: app.value.s("app_path"), size: 54)

            VStack(alignment: .leading, spacing: 4) {
                Text(app.name)
                    .font(.title2.weight(.bold))
                    .lineLimit(1)

                HStack(spacing: 6) {
                    StatusDot(color: app.statusColor, size: 7)
                    Text(app.mountStatusText)
                        .foregroundStyle(app.pending || app.incomplete ? Color.orange : Color.secondary)
                    if !version.isEmpty && app.value.b("installed", true) {
                        Text("·").foregroundStyle(.tertiary)
                        Text(version).foregroundStyle(.secondary)
                    }
                    if let bytes = app.bytesValue {
                        Text("·").foregroundStyle(.tertiary)
                        Text(formattedBytes(bytes))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.callout)
            }

            Spacer(minLength: 12)

            HStack(spacing: 8) {
                if isBusy {
                    ProgressView().controlSize(.small)
                }

                if app.incomplete {
                    SoftTintButton(title: "继续任务", prominent: true, disabled: isBusy) {
                        model.beginFlow(app)
                    }
                } else if app.pending {
                    SoftTintButton(title: "打开检查", disabled: isBusy || !app.value.b("installed", true)) {
                        model.openApp(app)
                    }
                    SoftTintButton(title: "验收", tint: .orange, prominent: true, disabled: isBusy) {
                        model.beginFlow(app)
                    }
                } else if app.migrated {
                    if app.mounted {
                        SoftTintButton(title: "安全卸载", tint: .secondary, disabled: isBusy) {
                            onRequestUnmount(app)
                        }
                        SoftTintButton(title: "打开应用", prominent: true, disabled: isBusy || !app.value.b("installed", true)) {
                            model.openApp(app)
                        }
                    } else {
                        SoftTintButton(title: "打开", disabled: isBusy || !app.value.b("installed", true)) {
                            model.openApp(app)
                        }
                        SoftTintButton(title: "挂载", prominent: true, disabled: isBusy) {
                            model.perform("mount", app: app)
                        }
                    }
                }
            }
        }
    }

    private func storagePathsSection(_ app: BridgeApp) -> some View {
        let activePaths = app.activePaths.isEmpty ? app.paths : app.activePaths
        return InsetSection("存储位置") {
            ForEach(Array(activePaths.enumerated()), id: \.offset) { index, path in
                let pathMounted = path.b("mounted")
                let pathBusy = path.b("busy")
                let pathMessage = path.s("message")
                let source = path.s("source")

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .center, spacing: 8) {
                        StatusDot(color: pathBusy ? .secondary : (pathMounted ? .green : .orange), size: 7)
                        Text(model.destination(path))
                            .font(.body.weight(.medium))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Text(formattedBytes(path["bytes"]))
                            .font(.callout)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 8) {
                        Text(abbreviatedPath(source))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                            .help(source)
                        Spacer()
                        if !source.isEmpty {
                            Button {
                                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: source)])
                            } label: {
                                Image(systemName: "folder")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("在 Finder 中显示")
                        }
                    }

                    if !pathMessage.isEmpty {
                        Text(pathMessage)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)

                if index < activePaths.count - 1 {
                    InsetDivider(leading: 31)
                }
            }
        }
    }

    private func automationSection(_ app: BridgeApp) -> some View {
        InsetSection(
            "自动化",
            footer: app.pending ? "完成验收后可调整。" : "挂载后自动打开每个周期仅触发一次。"
        ) {
            HStack {
                Text("自动挂载")
                    .font(.body)
                Spacer()
                Toggle("", isOn: Binding(
                    get: { app.value.b("auto_mount") },
                    set: { model.setting(app, "auto_mount", $0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            InsetDivider(leading: 16)

            HStack {
                Text("挂载后自动打开")
                    .font(.body)
                Spacer()
                Toggle("", isOn: Binding(
                    get: { app.value.b("auto_open") },
                    set: { model.setting(app, "auto_open", $0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .disabled(app.pending)
        .opacity(app.pending ? 0.6 : 1)
    }

    private func spaceAndBackupSection(_ app: BridgeApp) -> some View {
        InsetSection("空间与原件") {
            KeyValueRow(
                title: "外置数据",
                value: formattedBytes(app.value["bytes"]),
                valueColor: .primary
            )

            InsetDivider(leading: 16)

            KeyValueRow(
                title: "内置原件",
                value: app.originalRetained ? formattedBytes(app.backupBytes) : "已清理",
                valueColor: app.originalRetained ? .orange : .secondary
            )

            InsetDivider(leading: 16)

            KeyValueRow(
                title: "已释放本机空间",
                value: app.value["released_bytes"] is NSNull ? "未记录" : formattedBytes(app.value["released_bytes"]),
                valueColor: app.value.n("released_bytes") > 0 ? .green : .secondary
            )

            if app.canDeleteOriginal {
                InsetDivider(leading: 16)
                InsetActionRow(title: "清理内置原件备份…", tint: .red) {
                    onCleanupOriginal(app)
                }
            }
        }
    }

    private func maintenanceSection(_ app: BridgeApp) -> some View {
        InsetSection {
            if app.migrated {
                InsetActionRow(title: "还原到内置硬盘…", tint: .accentColor, showChevron: true) {
                    model.beginFlow(app)
                }
            } else {
                InsetActionRow(title: "安全卸载数据卷…", tint: .accentColor, disabled: !app.mounted) {
                    onRequestUnmount(app)
                }
            }
        }
    }

    private var emptyOnboardingView: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 8) {
                    Image(systemName: "externaldrive")
                        .font(.system(size: 40, weight: .light))
                        .foregroundStyle(.tertiary)
                    Text("尚未外置应用")
                        .font(.title3.weight(.semibold))
                }
                .padding(.top, 44)

                InsetSection {
                    onboardingRow(
                        title: "完全磁盘访问权限",
                        status: model.needsAuthorization ? "未授权" : (model.authorizationChecked ? "已就绪" : "检查中"),
                        done: model.authorizationChecked && !model.needsAuthorization,
                        actionTitle: model.needsAuthorization ? "前往设置" : nil,
                        action: model.openAuthorization
                    )
                    InsetDivider(leading: 16)
                    onboardingRow(
                        title: "外置硬盘",
                        status: model.disks.first?.s("name") ?? (model.disksLoading ? "读取中" : "未连接"),
                        done: !model.disks.isEmpty,
                        actionTitle: model.disks.isEmpty ? "刷新" : nil,
                        action: { model.refreshDisks() }
                    )
                    InsetDivider(leading: 16)
                    InsetActionRow(title: "从“全部应用”选择迁移…", showChevron: true) {
                        model.selectPage("applications")
                    }
                }
                .frame(maxWidth: 460)
            }
            .padding(28)
            .frame(maxWidth: .infinity)
        }
        .background(AppleSurface.canvas)
    }

    private func onboardingRow(
        title: String,
        status: String,
        done: Bool,
        actionTitle: String?,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.body)
            Spacer()
            if done {
                Text(status)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else if let actionTitle {
                SoftTintButton(title: actionTitle, action: action)
            } else {
                Text(status)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }
}
