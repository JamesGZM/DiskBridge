import SwiftUI

struct SpaceCleanupView: View {
    @ObservedObject var model: BridgeModel
    let onCleanupOriginal: (BridgeApp) -> Void
    let onCleanupRetained: (Object) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("空间与备份")
                    .font(.title2.weight(.bold))

                storageOverviewCard

                let activeOriginals = model.activeOriginalBackupApps
                let historicalOriginals = model.historicalOriginalBackupApps
                let retainedCopies = model.retained

                if !activeOriginals.isEmpty {
                    InsetSection(
                        "内置原件备份",
                        footer: "清理内置原件后释放本机空间。"
                    ) {
                        ForEach(Array(activeOriginals.enumerated()), id: \.element.id) { index, app in
                            originalBackupRow(app: app, subtitle: originalPathSummary(app))
                            if index < activeOriginals.count - 1 {
                                InsetDivider(leading: 56)
                            }
                        }
                    }
                }

                if !historicalOriginals.isEmpty {
                    InsetSection("历史原件备份") {
                        ForEach(Array(historicalOriginals.enumerated()), id: \.element.id) { index, app in
                            originalBackupRow(app: app, subtitle: originalPathSummary(app, fallback: "历史归档"))
                            if index < historicalOriginals.count - 1 {
                                InsetDivider(leading: 56)
                            }
                        }
                    }
                }

                if !retainedCopies.isEmpty {
                    InsetSection(
                        "外置保留副本",
                        footer: "还原后保留的外置镜像，不影响当前数据。"
                    ) {
                        ForEach(Array(retainedCopies.enumerated()), id: \.element.retainedRowID) { index, copy in
                            retainedCopyRow(copy)
                            if index < retainedCopies.count - 1 {
                                InsetDivider(leading: 56)
                            }
                        }
                    }
                }

                if activeOriginals.isEmpty && historicalOriginals.isEmpty && retainedCopies.isEmpty {
                    InsetSection {
                        VStack(spacing: 8) {
                            Image(systemName: "archivebox")
                                .font(.system(size: 34, weight: .light))
                                .foregroundStyle(.tertiary)
                            Text("暂无可清理的副本")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 40)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: 780, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(AppleSurface.canvas)
    }

    private var storageOverviewCard: some View {
        let external = model.totalExternalBytes
        let reclaimableOriginals = model.reclaimableOriginalBackupBytes
        let pendingOriginals = model.pendingOriginalBackupBytes
        let retained = model.totalRetainedBytes
        let released = model.totalConfirmedReleasedBytes
        let totalBar = max(Int64(1), external + reclaimableOriginals + retained)
        let totalReclaimable = reclaimableOriginals + retained

        let segments: [StorageSegment] = [
            external > 0 ? StorageSegment(id: "external", label: "已外置", bytes: external, color: .blue) : nil,
            reclaimableOriginals > 0 ? StorageSegment(id: "original", label: "内置原件", bytes: reclaimableOriginals, color: .orange) : nil,
            retained > 0 ? StorageSegment(id: "retained", label: "外置副本", bytes: retained, color: .purple) : nil
        ].compactMap { $0 }

        return InsetSection(
            footer: pendingOriginals > 0
                ? "另有 \(formattedBytes(pendingOriginals)) 待验收应用的原件，验收后可清理。"
                : nil
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("外置与备份占用")
                        .font(.headline)
                    Spacer()
                    HStack(spacing: 12) {
                        if totalReclaimable > 0 {
                            Text("可清理 \(formattedBytes(totalReclaimable))")
                                .foregroundStyle(.orange)
                        }
                        if released > 0 {
                            Text("已释放 \(formattedBytes(released))")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.callout)
                    .monospacedDigit()
                }

                if !segments.isEmpty {
                    SegmentedStorageBar(segments: segments, total: totalBar)
                } else {
                    Text("当前没有外置数据或备份副本。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
        }
    }

    private func originalBackupRow(app: BridgeApp, subtitle: String) -> some View {
        let isBusy = model.pendingAppIDs.contains(app.id)
        return HStack(spacing: 12) {
            AppIconView(path: app.value.s("app_path"), size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name)
                    .font(.body.weight(.medium))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            if isBusy {
                ProgressView().controlSize(.mini)
            }
            Text(formattedBytes(app.backupBytes))
                .font(.callout)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            SoftTintButton(title: "清理", tint: .red, disabled: isBusy) {
                onCleanupOriginal(app)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func retainedCopyRow(_ copy: Object) -> some View {
        let copyID = copy.s("id")
        let isBusy = model.pendingCopyIDs.contains(copyID)
        let diskName = copy.s("volume_name")
        let folder = copy.s("folder")
        let location = diskName.isEmpty ? folder : "\(diskName) / \(folder)"

        return HStack(spacing: 12) {
            if !copy.s("app_path").isEmpty {
                AppIconView(path: copy.s("app_path"), size: 28)
            } else {
                DiskIconView(path: nil, connected: false, size: 28)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(copy.s("name"))
                    .font(.body.weight(.medium))
                Text(location)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            if isBusy {
                ProgressView().controlSize(.mini)
            }
            Text(formattedBytes(copy["bytes"]))
                .font(.callout)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            SoftTintButton(title: "清理", tint: .red, disabled: isBusy) {
                onCleanupRetained(copy)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func originalPathSummary(_ app: BridgeApp, fallback: String = "内置原件") -> String {
        let originals = app.paths.filter { $0.b("original_retained") }.map { abbreviatedPath($0.s("original")) }.filter { !$0.isEmpty }
        if originals.isEmpty { return fallback }
        if originals.count == 1 { return originals[0] }
        return "\(originals[0]) 等 \(originals.count) 项"
    }
}

private extension Dictionary where Key == String, Value == Any {
    var retainedRowID: String { "\(b("archived")):\(s("id"))" }
}
