import SwiftUI
import AppKit

struct AppCatalogView: View {
    @ObservedObject var model: BridgeModel
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            // Top bar: search, filter, sort, scan
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .font(.callout)
                    TextField("搜索名称、缩写或拼音", text: $model.search)
                        .textFieldStyle(.plain)
                        .focused($searchFocused)
                        .focusEffectDisabled()
                    if !model.search.isEmpty {
                        Button {
                            model.search = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: 250)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(AppleSurface.card)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            searchFocused ? Color.accentColor.opacity(0.65) : AppleSurface.hairline,
                            lineWidth: searchFocused ? 1.5 : 0.5
                        )
                )

                Picker("筛选", selection: $model.filter) {
                    Text("全部").tag("all")
                    Text("未迁移").tag("unmigrated")
                    Text("已外置").tag("migrated")
                    if !model.attentionApps.isEmpty {
                        Text("待处理").tag("attention")
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: model.attentionApps.isEmpty ? 204 : 268)

                Spacer()

                Menu {
                    Picker("排序方式", selection: $model.sortField) {
                        Text("名称").tag("name")
                        Text("数据大小").tag("size")
                        Text("安装时间").tag("installed")
                    }
                } label: {
                    Label(sortLabel, systemImage: "arrow.up.arrow.down")
                }

                SoftTintButton(
                    title: model.measuringSizes ? "统计中…" : "统计大小",
                    tint: .accentColor,
                    disabled: model.measuringSizes
                ) {
                    model.send("request_sizes")
                }
                .help("在后台统计未迁移应用的数据占用")
            }
            .padding(.horizontal, 24)
            .padding(.top, 14)
            .padding(.bottom, 12)

            if let scanTask = model.sizeScanTask {
                sizeScanStrip(scanTask)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 10)
            }

            // Authentic iOS Storage grouped list
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if model.loading && model.apps.isEmpty {
                        InsetSection {
                            HStack(spacing: 10) {
                                ProgressView().controlSize(.small)
                                Text("正在读取本机应用…")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 44)
                            .frame(maxWidth: .infinity)
                        }
                    } else if model.visibleApps.isEmpty {
                        InsetSection {
                            VStack(spacing: 8) {
                                Image(systemName: "magnifyingglass")
                                    .font(.title2)
                                    .foregroundStyle(.tertiary)
                                Text("没有匹配的应用")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 44)
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        InsetSection {
                            LazyVStack(spacing: 0) {
                                ForEach(Array(model.visibleApps.enumerated()), id: \.element.id) { index, app in
                                    CatalogAppRow(model: model, app: app)
                                    if index < model.visibleApps.count - 1 {
                                        InsetDivider(leading: 58)
                                    }
                                }
                            }
                        }
                    }

                    HStack(spacing: 14) {
                        Text("\(model.visibleApps.count) 个应用")
                            .monospacedDigit()
                        if model.totalExternalBytes > 0 {
                            Text("·").foregroundStyle(.tertiary)
                            Text("已外置 \(formattedBytes(model.totalExternalBytes))")
                                .monospacedDigit()
                        }
                        if model.reclaimableOriginalBackupBytes > 0 {
                            Text("·").foregroundStyle(.tertiary)
                            Button {
                                model.selectPage("space")
                            } label: {
                                Text("可清理原件 \(formattedBytes(model.reclaimableOriginalBackupBytes))")
                                    .monospacedDigit()
                                    .foregroundStyle(.orange)
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 22)
                .frame(maxWidth: 880, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .background(AppleSurface.canvas)
        .onChange(of: model.attentionApps.isEmpty) { _, empty in
            if empty && model.filter == "attention" {
                model.filter = "all"
            }
        }
    }

    private var sortLabel: String {
        switch model.sortField {
        case "size": return "按大小"
        case "installed": return "按安装时间"
        default: return "按名称"
        }
    }

    private func sizeScanStrip(_ task: BridgeTask) -> some View {
        let index = task.value.n("path_index")
        let total = max(Int64(1), task.value.n("path_total"))
        let currentName = task.value.s("app_name")

        return HStack(spacing: 10) {
            ProgressView().controlSize(.mini)
            Text(currentName.isEmpty ? "统计数据大小…" : "\(currentName) (\(index)/\(total))")
                .font(.caption)
                .monospacedDigit()
                .lineLimit(1)
            ProgressView(value: Double(min(index, total)), total: Double(total))
                .frame(maxWidth: 160)
            Spacer()
            Button("停止") {
                model.send("cancel", ["task_id": task.id])
            }
            .font(.caption)
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: 832)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(AppleSurface.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(AppleSurface.hairline, lineWidth: 0.5)
        )
    }
}

private struct CatalogAppRow: View {
    @ObservedObject var model: BridgeModel
    let app: BridgeApp
    @State private var hovered = false

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy/MM/dd"
        return formatter
    }()

    private var subtitleText: String {
        if app.isManagedWorkspaceApp {
            return model.appDestination(app)
        }
        var parts: [String] = []
        let version = app.value.s("version")
        if !version.isEmpty && app.value.b("installed", true) { parts.append(version) }
        if let date = app.installedDate { parts.append(Self.dateFormatter.string(from: date)) }
        if parts.isEmpty { return app.value.b("installed", true) ? "本机" : "未安装" }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            AppIconView(path: app.value.s("app_path"), size: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(app.name)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                    if app.isManagedWorkspaceApp {
                        if model.pendingAppIDs.contains(app.id) || app.busy {
                            ProgressView().controlSize(.mini)
                        } else {
                            StatusDot(color: app.statusColor, size: 6)
                        }
                        Text(app.mountStatusText)
                            .font(.caption)
                            .foregroundStyle(app.pending || app.incomplete ? Color.orange : Color.secondary)
                    }
                }
                Text(subtitleText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 12)

            sizeIndicator
                .frame(minWidth: 74, alignment: .trailing)

            trailingControl
                .frame(minWidth: 82, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(hovered ? AppleSurface.hoverFill : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onTapGesture {
            if app.isManagedWorkspaceApp {
                model.openManagedApp(app)
            }
        }
        .contextMenu {
            if !app.value.b("own") {
                if app.migrated {
                    Button("管理外置设置") { model.openManagedApp(app) }
                    Button("还原到内置硬盘…") { model.beginFlow(app) }
                } else if app.pending {
                    Button("应用验收…") { model.beginFlow(app) }
                    Button("查看详情") { model.openManagedApp(app) }
                } else if app.incomplete {
                    Button("继续任务…") { model.beginFlow(app) }
                } else {
                    Button("迁移到外置硬盘…") { model.beginFlow(app) }
                }
                Button("统计数据大小") { model.perform("estimate", app: app) }
            }
            let path = app.value.s("app_path")
            if !path.isEmpty && exists(path) {
                Divider()
                Button("在 Finder 中显示") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                }
            }
        }
    }

    @ViewBuilder
    private var sizeIndicator: some View {
        let status = app.value.s("size_status")
        if status == "reading" || (!app.isManagedWorkspaceApp && model.pendingAppIDs.contains(app.id)) {
            ProgressView().controlSize(.mini)
        } else if let bytes = app.bytesValue {
            Text(formattedBytes(bytes))
                .font(.callout)
                .monospacedDigit()
                .foregroundStyle(.primary)
        } else if app.value.b("own") {
            Text("—")
                .font(.callout)
                .foregroundStyle(.tertiary)
        } else if status == "not_found" {
            Text("未发现")
                .font(.caption)
                .foregroundStyle(.tertiary)
        } else if status == "unknown" {
            Text("无法读取")
                .font(.caption)
                .foregroundStyle(.tertiary)
        } else {
            Button("测算") {
                model.perform("estimate", app: app)
            }
            .font(.caption)
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("统计此应用的数据占用")
        }
    }

    @ViewBuilder
    private var trailingControl: some View {
        if app.value.b("own") {
            Text("盘桥")
                .font(.caption)
                .foregroundStyle(.tertiary)
        } else if app.incomplete {
            SoftTintButton(title: "继续", tint: .orange) {
                model.beginFlow(app)
            }
        } else if app.pending {
            SoftTintButton(title: "验收", tint: .orange, prominent: true) {
                model.beginFlow(app)
            }
        } else if app.migrated {
            HStack(spacing: 4) {
                Text("管理")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        } else {
            SoftTintButton(title: "迁移") {
                model.beginFlow(app)
            }
        }
    }
}
