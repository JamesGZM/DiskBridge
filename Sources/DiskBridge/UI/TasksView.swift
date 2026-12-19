import SwiftUI

struct TasksView: View {
    @ObservedObject var model: BridgeModel
    let onRequestClearHistory: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            taskListColumn
                .frame(width: 284)
            Divider()
            ScrollView {
                TaskDetailInspector(model: model)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 24)
                    .frame(maxWidth: 700, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .background(AppleSurface.canvas)
        }
        .onAppear {
            if model.selectedTask == nil, let first = model.visibleTasks.first {
                model.selectTask(first.id)
            }
        }
    }

    private var taskListColumn: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                Picker("任务筛选", selection: $model.taskFilter) {
                    Text("全部").tag("all")
                    Text("进行中").tag("active")
                    Text("已完成").tag("complete")
                    Text("需处理").tag("attention")
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                HStack {
                    Button("挂载全部") {
                        model.mountAll(visible: true)
                    }
                    .font(.callout)
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)

                    Spacer()

                    Button("清理记录") {
                        onRequestClearHistory()
                    }
                    .font(.callout)
                    .buttonStyle(.plain)
                    .foregroundStyle(model.clearingTasks || !model.tasks.contains { !$0.active } ? Color.secondary.opacity(0.45) : Color.secondary)
                    .disabled(model.clearingTasks || !model.tasks.contains { !$0.active })
                }
                .padding(.horizontal, 2)
            }
            .padding(12)

            Divider()

            if model.visibleTasks.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "tray")
                        .font(.title2)
                        .foregroundStyle(.tertiary)
                    Text("无任务记录")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(model.visibleTasks) { task in
                            taskListRow(task)
                        }
                    }
                    .padding(10)
                }
            }
        }
        .background(AppleSurface.sourceColumn)
    }

    private func taskListRow(_ task: BridgeTask) -> some View {
        let isSelected = model.selectedTask == task.id
        return Button {
            model.selectTask(task.id)
        } label: {
            HStack(alignment: .center, spacing: 10) {
                taskLeadingIcon(task)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(task.title)
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(task.stateName)
                            .font(.caption2)
                            .foregroundStyle(taskColor(task))
                    }
                    let subtitle = task.value.s("app_name", task.value.s("label"))
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? AppleSurface.selectionFill : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            if !task.active {
                Button("清理此任务记录", role: .destructive) {
                    model.clearTasks(task.id)
                }
                .disabled(model.clearingTasks)
            }
        }
    }

    @ViewBuilder
    private func taskLeadingIcon(_ task: BridgeTask) -> some View {
        if task.phase == "running" {
            ProgressView()
                .controlSize(.small)
                .frame(width: 18, height: 18)
        } else {
            let symbol = task.phase == "complete"
                ? "checkmark.circle.fill"
                : task.attention ? "exclamationmark.circle.fill" : "clock.fill"
            Image(systemName: symbol)
                .font(.callout)
                .foregroundStyle(taskColor(task))
                .frame(width: 18, height: 18)
        }
    }

    private func taskColor(_ task: BridgeTask) -> Color {
        switch task.phase {
        case "complete": return .green
        case "running": return .accentColor
        case "waiting", "queued": return .secondary
        default: return .orange
        }
    }
}

private struct TaskDetailInspector: View {
    @ObservedObject var model: BridgeModel

    var body: some View {
        let row = model.taskDetail
        let phase = row.s("phase")
        let active = ["queued", "running", "waiting"].contains(phase)

        VStack(alignment: .leading, spacing: 20) {
            if row.isEmpty {
                InsetSection {
                    VStack(spacing: 8) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 32, weight: .light))
                            .foregroundStyle(.tertiary)
                        Text("选择任务查看进度与结果")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 48)
                    .frame(maxWidth: .infinity)
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(actionNames[row.s("action")] ?? "后台任务")
                                .font(.title2.weight(.bold))
                            StatusDot(color: phaseColor(phase), size: 7)
                            Text(phaseDisplay(phase))
                                .font(.callout)
                                .foregroundStyle(phaseColor(phase))
                        }
                        if !row.s("app_name").isEmpty {
                            Text(row.s("app_name"))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    HStack(spacing: 8) {
                        if active {
                            SoftTintButton(title: "安全停止", tint: .secondary) {
                                model.send("cancel", ["task_id": row.s("id")])
                            }
                        } else {
                            if ["failed", "stopped", "interrupted"].contains(phase) && !row.s("action").hasPrefix("delete_") {
                                SoftTintButton(title: "重试", prominent: true) {
                                    model.send("retry_task", ["task_id": row.s("id")]) { response in
                                        let nextID = response.o("result").s("task_id")
                                        if !nextID.isEmpty { model.selectTask(nextID) }
                                    }
                                }
                            }
                            SoftTintButton(title: "清理", tint: .red, disabled: model.clearingTasks) {
                                model.clearTasks(row.s("id"))
                            }
                        }
                    }
                }

                let elapsed = row.d("elapsed") + (active ? max(0, Date().timeIntervalSince1970 - row.d("updated_ns") / 1e9) : 0)
                InsetSection("进度") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(row.s("label", active ? "排队中" : phaseDisplay(phase)))
                                .font(.body.weight(.medium))
                            Spacer()
                            if row.n("path_total") > 1 {
                                Text("\(row.n("path_index")) / \(row.n("path_total"))")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if active {
                            if row.n("total") > 0 {
                                ProgressView(value: min(row.d("done"), row.d("total")), total: row.d("total"))
                                    .progressViewStyle(.linear)
                            } else {
                                ProgressView()
                                    .progressViewStyle(.linear)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)

                    InsetDivider(leading: 16)
                    KeyValueRow(title: "已用时间", value: formattedDuration(elapsed))

                    if row.n("total") > 0 {
                        InsetDivider(leading: 16)
                        KeyValueRow(
                            title: "已处理",
                            value: formattedBytes(row["done"]) + " / " + formattedBytes(row["total"]),
                            valueColor: .primary
                        )
                        InsetDivider(leading: 16)
                        let rate = row.d("rate")
                        let speedText = formattedBytes(row["rate"]) + "/秒"
                            + ((active && rate > 0) ? " · 剩余约 " + formattedDuration(max(0, (row.d("total") - row.d("done")) / rate)) : "")
                        KeyValueRow(title: "速度", value: speedText)
                    }
                }

                if !row.s("note").isEmpty {
                    InlineNoticeBanner(icon: "info.circle.fill", tint: .blue, title: row.s("note"))
                }

                if !row.s("message").isEmpty {
                    InlineNoticeBanner(
                        icon: "exclamationmark.triangle.fill",
                        tint: .orange,
                        title: row.s("message"),
                        actionTitle: row.s("reason") == "authorization" ? "前往授权" : nil,
                        action: row.s("reason") == "authorization" ? model.openAuthorization : nil
                    )
                }

                let results = row.o("results")
                if !results.isEmpty {
                    let keys = results.keys.sorted()
                    InsetSection("结果") {
                        ForEach(Array(keys.enumerated()), id: \.element) { index, key in
                            let item = results.o(key)
                            let ok = item.b("ok")
                            HStack(spacing: 10) {
                                Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                    .foregroundStyle(ok ? .green : .orange)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.s("name", key))
                                        .font(.body)
                                    Text(item.s("message"))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if !item.s("launch_note").isEmpty {
                                        Text(item.s("launch_note"))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)

                            if index < keys.count - 1 {
                                InsetDivider(leading: 42)
                            }
                        }
                    }
                }

                if let app = model.apps.first(where: { $0.id == row.s("group_id", row.s("app_id")) }), app.pending {
                    InsetSection("应用验收", footer: "打开应用核对历史记录与附件正常后再完成验收。") {
                        InsetActionRow(title: "打开 \(app.name) 检查", showChevron: true) {
                            model.openApp(app)
                        }
                        InsetDivider(leading: 16)
                        InsetActionRow(title: "确认正常，完成验收", tint: .green) {
                            model.perform("confirm", app: app)
                        }
                    }
                }
            }
        }
    }

    private func phaseDisplay(_ phase: String) -> String {
        switch phase {
        case "queued": return "排队中"
        case "running": return "进行中"
        case "waiting": return "等待中"
        case "complete": return "已完成"
        case "stopped": return "已停止"
        case "interrupted": return "已中断"
        default: return "失败"
        }
    }

    private func phaseColor(_ phase: String) -> Color {
        switch phase {
        case "complete": return .green
        case "running": return .accentColor
        case "queued", "waiting": return .secondary
        default: return .orange
        }
    }
}
