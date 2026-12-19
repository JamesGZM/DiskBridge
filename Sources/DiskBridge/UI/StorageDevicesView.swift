import SwiftUI
import AppKit

struct StorageDevicesView: View {
    @ObservedObject var model: BridgeModel
    let onRequestUnmount: ([BridgeApp], String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .firstTextBaseline) {
                    Text("存储设备")
                        .font(.title2.weight(.bold))
                    Spacer()
                    SoftTintButton(
                        title: model.disksLoading ? "读取中…" : "刷新",
                        tint: .accentColor,
                        disabled: model.disksLoading
                    ) {
                        model.refreshDisks()
                    }
                }

                if model.knownDisks.isEmpty && !model.disksLoading {
                    InsetSection {
                        VStack(spacing: 8) {
                            Image(systemName: "externaldrive")
                                .font(.system(size: 36, weight: .light))
                                .foregroundStyle(.tertiary)
                            Text("未连接外置硬盘")
                                .font(.headline)
                            Text("连接可写的外置硬盘后即可用于迁移。")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 42)
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    ForEach(model.knownDisks, id: \.diskRowID) { disk in
                        DiskCardView(
                            model: model,
                            disk: disk,
                            onRequestUnmount: onRequestUnmount
                        )
                    }
                }

                Text("拔盘前请先退出应用并安全卸载，再于 Finder 推出。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: 780, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(AppleSurface.canvas)
    }
}

private extension Dictionary where Key == String, Value == Any {
    var diskRowID: String { s("uuid").lowercased() }
}

private struct DiskCardView: View {
    @ObservedObject var model: BridgeModel
    let disk: Object
    let onRequestUnmount: ([BridgeApp], String) -> Void
    @State private var showDiskInfo = false

    var body: some View {
        let uuid = disk.s("uuid")
        let current = model.disks.first { $0.s("uuid").lowercased() == uuid.lowercased() }
        let related = model.relatedApps(uuid)
        let mountedApps = related.filter(\.mounted)
        let retainedOnDisk = model.retainedCopies(onDisk: uuid)
        let diskMigrated = model.diskMigratedBytes(uuid)
        let isConnected = current != nil

        InsetSection {
            VStack(alignment: .leading, spacing: 0) {
                // Header
                HStack(alignment: .center, spacing: 12) {
                    DiskIconView(path: current?.s("path"), connected: isConnected, size: 36)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(disk.s("name"))
                                .font(.headline)
                            Button {
                                showDiskInfo.toggle()
                            } label: {
                                Image(systemName: "info.circle")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                            .popover(isPresented: $showDiskInfo, arrowEdge: .bottom) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("卷 UUID")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                    Text(uuid)
                                        .font(.caption.monospaced())
                                        .textSelection(.enabled)
                                }
                                .padding(12)
                            }
                            .help("查看磁盘 UUID")
                        }

                        HStack(spacing: 6) {
                            if let current {
                                let fs = current.s("filesystem")
                                if !fs.isEmpty {
                                    Text(fs.uppercased())
                                    Text("·").foregroundStyle(.tertiary)
                                }
                                Text("可用 \(formattedBytes(current["free"])) / \(formattedBytes(current["capacity"]))")
                                    .monospacedDigit()
                            } else {
                                Text(model.disksLoading ? "读取中…" : "未连接")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }

                    Spacer()

                    HStack(spacing: 10) {
                        if isConnected {
                            if mountedApps.isEmpty {
                                HStack(spacing: 4) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.caption)
                                    Text("可安全推出")
                                        .font(.caption.weight(.medium))
                                }
                                .foregroundStyle(.green)
                            } else {
                                SoftTintButton(title: "全部卸载 (\(mountedApps.count))", tint: .orange) {
                                    onRequestUnmount(mountedApps, "安全卸载「\(disk.s("name"))」上的全部 \(mountedApps.count) 个应用？")
                                }
                            }

                            if let current {
                                Button {
                                    NSWorkspace.shared.open(URL(fileURLWithPath: current.s("path")))
                                } label: {
                                    Image(systemName: "folder")
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help("在 Finder 中打开")
                            }
                        } else {
                            Text("未连接")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)

                // Segmented storage bar
                if let current {
                    let capacity = current.n("capacity")
                    let free = current.n("free")
                    if capacity > 0 {
                        let used = max(Int64(0), capacity - free)
                        let bridgePart = min(used, diskMigrated)
                        let otherUsed = max(Int64(0), used - bridgePart)
                        let segments: [StorageSegment] = [
                            bridgePart > 0 ? StorageSegment(id: "bridge", label: "盘桥数据", bytes: bridgePart, color: .blue) : nil,
                            otherUsed > 0 ? StorageSegment(id: "other", label: "其他已用", bytes: otherUsed, color: Color.secondary.opacity(0.42)) : nil,
                            StorageSegment(id: "free", label: "可用", bytes: free, color: Color.primary.opacity(0.14), fillsBar: false)
                        ].compactMap { $0 }

                        InsetDivider(leading: 16)

                        SegmentedStorageBar(segments: segments, total: capacity)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                    }
                }

                // Associated apps
                if !related.isEmpty {
                    InsetDivider(leading: 16)

                    ForEach(Array(related.enumerated()), id: \.element.id) { idx, app in
                        let isBusy = model.pendingAppIDs.contains(app.id) || app.busy
                        HStack(spacing: 10) {
                            AppIconView(path: app.value.s("app_path"), size: 26)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(app.name)
                                    .font(.body)
                                    .lineLimit(1)
                                HStack(spacing: 5) {
                                    if isBusy {
                                        ProgressView().controlSize(.mini)
                                    } else {
                                        StatusDot(color: app.statusColor, size: 6)
                                    }
                                    Text(app.mountStatusText)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if let bytes = app.bytesValue {
                                Text(formattedBytes(bytes))
                                    .font(.callout)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            if app.mounted {
                                SoftTintButton(title: "卸载", tint: .secondary, disabled: isBusy) {
                                    onRequestUnmount([app], "安全卸载 \(app.name) 数据卷？")
                                }
                            } else if isConnected && app.migrated {
                                SoftTintButton(title: "挂载", disabled: isBusy) {
                                    model.perform("mount", app: app)
                                }
                            }
                            Button {
                                model.openManagedApp(app)
                            } label: {
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                    .padding(.leading, 2)
                            }
                            .buttonStyle(.plain)
                            .help("查看应用详情")
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)

                        if idx < related.count - 1 {
                            InsetDivider(leading: 52)
                        }
                    }
                } else {
                    InsetDivider(leading: 16)
                    Text("无关联应用")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                }

                if !retainedOnDisk.isEmpty {
                    let retainedBytes = retainedOnDisk.reduce(Int64(0)) { $0 + $1.n("bytes") }
                    InsetDivider(leading: 16)
                    InsetActionRow(
                        title: "含 \(retainedOnDisk.count) 份外置旧副本",
                        tint: .orange,
                        trailingText: formattedBytes(retainedBytes),
                        showChevron: true
                    ) {
                        model.selectPage("space")
                    }
                }
            }
        }
    }
}
