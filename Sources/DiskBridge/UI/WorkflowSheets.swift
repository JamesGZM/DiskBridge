import SwiftUI
import AppKit

struct WorkflowSheet: View {
    @ObservedObject var model: BridgeModel
    let flow: BridgeFlow
    @Environment(\.dismiss) private var dismiss

    private var liveApp: BridgeApp {
        model.apps.first { $0.id == flow.app.id } ?? flow.app
    }

    private var sheetTitle: String {
        switch flow.kind {
        case "restore": return "还原 \(liveApp.name)"
        case "accept": return "验收 \(liveApp.name)"
        case "recover": return "继续 \(liveApp.name)"
        default: return "迁移 \(liveApp.name)"
        }
    }

    private var sheetSubtitle: String {
        switch flow.kind {
        case "migrate": return model.plan == nil ? "选择目录与目标硬盘" : "确认迁移"
        case "restore": return model.plan == nil ? "同步外置数据回内置硬盘" : "确认还原"
        case "accept": return "确认应用数据正常后开启自动挂载"
        default: return "从上次检查点继续"
        }
    }

    private var hasSelectedShared: Bool {
        model.candidates.contains { $0.b("shared") && model.chosenSources.contains($0.s("path")) }
    }

    private var canPreviewMigrate: Bool {
        !model.planBusy
            && !model.candidatesLoading
            && !model.chosenSources.isEmpty
            && !model.targetDisk.isEmpty
            && !model.targetFolder.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (!hasSelectedShared || model.sharedConfirmed)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                AppIconView(path: liveApp.value.s("app_path"), size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(sheetTitle)
                        .font(.title3.weight(.bold))
                    Text(sheetSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.top, 20)
            .padding(.bottom, 14)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if !model.error.isEmpty {
                        InlineNoticeBanner(
                            icon: "exclamationmark.triangle.fill",
                            tint: .orange,
                            title: model.error,
                            dismiss: { model.error = "" }
                        )
                    }

                    if flow.kind != "accept" {
                        RunningAppCheckBanner(model: model, app: liveApp)
                    }

                    contentBody
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 16)
            }
            .background(AppleSurface.canvas)

            Divider()

            HStack(spacing: 10) {
                if model.planBusy {
                    ProgressView().controlSize(.small)
                    Text("核对中…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)

                footerPrimaryActions
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 13)
            .background(AppleSurface.card)
        }
        .frame(width: 600)
        .frame(minHeight: flow.kind == "migrate" ? 460 : 250, maxHeight: 640)
    }

    @ViewBuilder
    private var contentBody: some View {
        switch flow.kind {
        case "accept":
            InsetSection {
                Text("请打开 \(liveApp.name) 检查旧记录、附件与搜索。确认正常后启用自动挂载，内置原件不会自动删除。")
                    .font(.callout)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case "recover":
            InsetSection {
                Text("将按已保存的检查点核对并继续未完成的任务，已复制数据与原件保持不变。")
                    .font(.callout)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case "restore":
            if let plan = model.plan {
                restorePreviewBody(plan)
            } else {
                InsetSection {
                    Text("将外置盘最新数据同步并校验回内置硬盘，外置副本默认保留。请先退出应用并保持外置盘连接。")
                        .font(.callout)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        default:
            if let plan = model.plan {
                migratePreviewBody(plan)
            } else {
                migrateConfigBody
            }
        }
    }

    private func restorePreviewBody(_ plan: Object) -> some View {
        let enough = plan.b("enough_space")
        let paths = plan["paths"] as? [String] ?? []

        return VStack(alignment: .leading, spacing: 14) {
            if !enough {
                InlineNoticeBanner(
                    icon: "internaldrive.fill",
                    tint: .orange,
                    title: "内置硬盘可用空间不足"
                )
            }

            InsetSection("空间核对") {
                KeyValueRow(title: "待还原数据", value: formattedBytes(plan["bytes"]), valueColor: .primary)
                InsetDivider(leading: 16)
                KeyValueRow(
                    title: "内置盘可用",
                    value: formattedBytes(plan["free"]),
                    valueColor: enough ? .green : .orange
                )
            }

            if !paths.isEmpty {
                InsetSection("目录") {
                    ForEach(Array(paths.enumerated()), id: \.offset) { index, path in
                        Text(abbreviatedPath(path))
                            .font(.callout)
                            .textSelection(.enabled)
                            .help(path)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                        if index < paths.count - 1 { InsetDivider(leading: 16) }
                    }
                }
            }
        }
    }

    private var migrateConfigBody: some View {
        VStack(alignment: .leading, spacing: 16) {
            InsetSection("目标位置") {
                if model.disks.isEmpty {
                    HStack(spacing: 10) {
                        Text(model.disksLoading ? "读取外置硬盘…" : "未检测到可用外置硬盘")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        SoftTintButton(title: "刷新", disabled: model.disksLoading) {
                            model.refreshDisks()
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                } else {
                    HStack {
                        Text("目标硬盘")
                            .font(.body)
                            .frame(width: 78, alignment: .leading)
                        Picker("目标硬盘", selection: $model.targetDisk) {
                            Text("选择外置硬盘").tag("")
                            ForEach(model.disks.indices, id: \.self) { index in
                                let disk = model.disks[index]
                                Text("\(disk.s("name"))（可用 \(formattedBytes(disk["free"]))）")
                                    .tag(disk.s("uuid"))
                            }
                        }
                        .labelsHidden()
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }

                InsetDivider(leading: 16)

                HStack {
                    Text("外置目录")
                        .font(.body)
                        .frame(width: 78, alignment: .leading)
                    TextField("Cache/应用名称", text: $model.targetFolder)
                        .textFieldStyle(.roundedBorder)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }

            InsetSection(
                "数据目录",
                headerTrailing: {
                    Button {
                        model.addSources()
                    } label: {
                        Text("添加目录…")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                }
            ) {
                if model.candidatesLoading {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text("扫描数据目录…")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                } else if model.candidates.isEmpty {
                    Text("未自动发现目录，可手动添加。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                } else {
                    ForEach(Array(model.candidates.enumerated()), id: \.offset) { index, item in
                        let path = item.s("path")
                        let isShared = item.b("shared")
                        let isTiny = item.b("tiny")
                        let displayName = URL(fileURLWithPath: path).lastPathComponent

                        HStack(alignment: .center, spacing: 10) {
                            Toggle("", isOn: Binding(
                                get: { model.chosenSources.contains(path) },
                                set: { enabled in
                                    if enabled { model.chosenSources.insert(path) }
                                    else { model.chosenSources.remove(path) }
                                }
                            ))
                            .labelsHidden()
                            .toggleStyle(.checkbox)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(displayName)
                                    .font(.body.weight(.medium))
                                    .lineLimit(1)
                                Text(abbreviatedPath(path))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .textSelection(.enabled)
                                    .help(path)
                            }

                            Spacer(minLength: 8)

                            if isShared {
                                Text("共享容器")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            } else if isTiny {
                                Text("< 1 MB")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)

                        if index < model.candidates.count - 1 {
                            InsetDivider(leading: 42)
                        }
                    }
                }
            }

            if hasSelectedShared {
                Toggle("确认迁移共享容器（可能影响同厂商其他应用）", isOn: $model.sharedConfirmed)
                    .toggleStyle(.checkbox)
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 6)
            }
        }
    }

    private func migratePreviewBody(_ plan: Object) -> some View {
        let profiles = plan.list("profiles")

        return VStack(alignment: .leading, spacing: 14) {
            InsetSection(
                "摘要",
                footer: "复制并 SHA-256 校验通过后切换挂载，内置原件默认保留。"
            ) {
                KeyValueRow(title: "总数据量", value: formattedBytes(plan["bytes"]), valueColor: .primary)
                InsetDivider(leading: 16)
                KeyValueRow(title: "文件数", value: "\(plan.n("files"))")
                InsetDivider(leading: 16)
                KeyValueRow(title: "外置目标", value: plan.s("destination"))
            }

            if plan.b("retained_copy_preserved") {
                InlineNoticeBanner(
                    icon: "doc.on.doc.fill",
                    tint: .blue,
                    title: "目标已有历史副本，本次使用独立子目录"
                )
            }

            if !profiles.isEmpty {
                InsetSection("目录明细") {
                    ForEach(Array(profiles.enumerated()), id: \.offset) { index, profile in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(URL(fileURLWithPath: profile.s("mount_point")).lastPathComponent)
                                    .font(.body.weight(.medium))
                                Spacer()
                                Text(formattedBytes(profile["bytes"]))
                                    .font(.callout)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            Text(abbreviatedPath(profile.s("mount_point")))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(profile.s("mount_point"))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)

                        if index < profiles.count - 1 { InsetDivider(leading: 16) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var footerPrimaryActions: some View {
        switch flow.kind {
        case "accept":
            Button("打开应用") { model.openApp(liveApp) }
                .disabled(!liveApp.value.b("installed", true))
            Button("完成验收") {
                dismiss()
                model.perform("confirm", app: liveApp)
            }
            .buttonStyle(.borderedProminent)

        case "recover":
            Button("继续任务") {
                dismiss()
                model.perform("recover", app: liveApp, visible: true)
            }
            .buttonStyle(.borderedProminent)

        case "restore":
            if model.plan == nil {
                Button("核对空间", action: model.preview)
                    .buttonStyle(.borderedProminent)
                    .disabled(model.planBusy)
            } else {
                Button("返回") { model.plan = nil }
                Button("开始还原", action: model.startPlan)
                    .buttonStyle(.borderedProminent)
                    .disabled(!(model.plan?.b("enough_space") ?? false))
            }

        default:
            if model.plan == nil {
                Button("下一步", action: model.preview)
                    .buttonStyle(.borderedProminent)
                    .disabled(!canPreviewMigrate)
            } else {
                Button("返回") { model.plan = nil }
                Button("开始迁移", action: model.startPlan)
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}

struct OriginalCleanupSheet: View {
    @ObservedObject var model: BridgeModel
    let app: BridgeApp
    @Environment(\.dismiss) private var dismiss
    @State private var phrase = ""

    private var retainedPaths: [String] {
        app.paths.filter { $0.b("original_retained") }.map { $0.s("original") }.filter { !$0.isEmpty }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                AppIconView(path: app.value.s("app_path"), size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("清理 \(app.name) 内置原件")
                        .font(.title3.weight(.bold))
                    Text("\(formattedBytes(app.backupBytes)) · 删除后不可撤销")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.top, 20)
            .padding(.bottom, 14)

            Divider()

            VStack(alignment: .leading, spacing: 14) {
                RunningAppCheckBanner(model: model, app: app)

                InsetSection("原件目录", footer: "当前工作数据不受影响。") {
                    if retainedPaths.isEmpty {
                        Text("待核对原件路径")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .padding(14)
                    } else {
                        ForEach(Array(retainedPaths.enumerated()), id: \.offset) { index, path in
                            Text(abbreviatedPath(path))
                                .font(.caption)
                                .textSelection(.enabled)
                                .help(path)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                            if index < retainedPaths.count - 1 { InsetDivider(leading: 16) }
                        }
                    }
                }

                InsetSection {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("输入「\(deletionConfirmation)」确认删除")
                            .font(.callout)
                        TextField(deletionConfirmation, text: $phrase)
                            .textFieldStyle(.roundedBorder)
                    }
                    .padding(14)
                }
            }
            .padding(22)
            .background(AppleSurface.canvas)

            Divider()

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("删除原件", role: .destructive) {
                    dismiss()
                    model.perform(
                        app.value.b("archived") ? "delete_archived_original" : "delete_original",
                        app: app,
                        values: ["phrase": phrase]
                    )
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(phrase != deletionConfirmation)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 13)
            .background(AppleSurface.card)
        }
        .frame(width: 520)
    }
}

struct RetainedCleanupSheet: View {
    @ObservedObject var model: BridgeModel
    let copy: Object
    @Environment(\.dismiss) private var dismiss
    @State private var phrase = ""

    private var locationText: String {
        let disk = copy.s("volume_name")
        let folder = copy.s("folder")
        return disk.isEmpty ? folder : "\(disk) / \(folder)"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if !copy.s("app_path").isEmpty {
                    AppIconView(path: copy.s("app_path"), size: 36)
                } else {
                    DiskIconView(path: nil, connected: false, size: 36)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("清理外置副本")
                        .font(.title3.weight(.bold))
                    Text("\(copy.s("name")) · \(formattedBytes(copy["bytes"]))")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.top, 20)
            .padding(.bottom, 14)

            Divider()

            VStack(alignment: .leading, spacing: 14) {
                InsetSection("位置", footer: "不影响已还原的本机工作数据。") {
                    KeyValueRow(title: "路径", value: locationText)
                    InsetDivider(leading: 16)
                    KeyValueRow(title: "大小", value: formattedBytes(copy["bytes"]), valueColor: .primary)
                }

                InsetSection {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("输入「\(deletionConfirmation)」确认删除")
                            .font(.callout)
                        TextField(deletionConfirmation, text: $phrase)
                            .textFieldStyle(.roundedBorder)
                    }
                    .padding(14)
                }
            }
            .padding(22)
            .background(AppleSurface.canvas)

            Divider()

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("删除副本", role: .destructive) {
                    dismiss()
                    model.deleteRetainedCopy(copy, phrase: phrase)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(phrase != deletionConfirmation)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 13)
            .background(AppleSurface.card)
        }
        .frame(width: 500)
    }
}
