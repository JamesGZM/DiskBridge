import SwiftUI
import AppKit

enum AppleSurface {
    static let canvas = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.110, green: 0.110, blue: 0.118, alpha: 1.0)
            : NSColor(srgbRed: 0.949, green: 0.949, blue: 0.969, alpha: 1.0)
    })
    static let card = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.165, green: 0.165, blue: 0.176, alpha: 1.0)
            : NSColor.white
    })
    static let sourceColumn = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.133, green: 0.133, blue: 0.145, alpha: 1.0)
            : NSColor(srgbRed: 0.976, green: 0.976, blue: 0.984, alpha: 1.0)
    })
    static let hairline = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor.white.withAlphaComponent(0.085)
            : NSColor.black.withAlphaComponent(0.075)
    })
    static let subtleFill = Color.primary.opacity(0.055)
    static let hoverFill = Color.primary.opacity(0.035)
    static let selectionFill = Color.accentColor.opacity(0.13)
}

enum AppIconCache {
    private static var icons: [String: NSImage] = [:]

    static func icon(for path: String) -> NSImage {
        guard !path.isEmpty else {
            return NSWorkspace.shared.icon(for: .applicationBundle)
        }
        if let cached = icons[path] { return cached }
        let image = exists(path) ? NSWorkspace.shared.icon(forFile: path) : NSWorkspace.shared.icon(for: .applicationBundle)
        if icons.count > 256 { icons.removeAll() }
        icons[path] = image
        return image
    }
}

struct AppIconView: View {
    let path: String
    var size: CGFloat = 32

    var body: some View {
        Image(nsImage: AppIconCache.icon(for: path))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
    }
}

struct DiskIconView: View {
    let path: String?
    let connected: Bool
    var size: CGFloat = 34

    var body: some View {
        if let path, connected, exists(path) {
            Image(nsImage: AppIconCache.icon(for: path))
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(connected ? Color.accentColor.opacity(0.12) : AppleSurface.subtleFill)
                Image(systemName: "externaldrive.fill")
                    .font(.system(size: size * 0.48, weight: .medium))
                    .foregroundStyle(connected ? Color.accentColor : Color.secondary)
            }
            .frame(width: size, height: size)
        }
    }
}

/// iOS / macOS System Settings squircle glyph badge (used in sidebar navigation).
struct SettingsIconBadge: View {
    let systemName: String
    let color: Color
    var size: CGFloat = 22

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [color.opacity(0.92), color],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            Image(systemName: systemName)
                .font(.system(size: size * 0.52, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }
}

/// Authentic iOS inset-grouped card container.
struct InsetSection<HeaderTrailing: View, Content: View>: View {
    let title: String?
    let footer: String?
    @ViewBuilder let headerTrailing: () -> HeaderTrailing
    @ViewBuilder let content: () -> Content

    init(
        _ title: String? = nil,
        footer: String? = nil,
        @ViewBuilder headerTrailing: @escaping () -> HeaderTrailing = { EmptyView() },
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.footer = footer
        self.headerTrailing = headerTrailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title, !title.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    headerTrailing()
                }
                .padding(.horizontal, 12)
            }
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(AppleSurface.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(AppleSurface.hairline, lineWidth: 0.5)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            if let footer, !footer.isEmpty {
                Text(footer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
                    .padding(.top, 1)
            }
        }
    }
}

struct InsetDivider: View {
    var leading: CGFloat = 16

    var body: some View {
        Divider()
            .padding(.leading, leading)
    }
}

/// Full-width iOS Settings interactive row (blue/red action or chevron navigation).
struct InsetActionRow: View {
    let title: String
    var tint: Color = .accentColor
    var trailingText: String? = nil
    var showChevron: Bool = false
    var disabled: Bool = false
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(disabled ? Color.secondary.opacity(0.6) : tint)
                Spacer()
                if let trailingText, !trailingText.isEmpty {
                    Text(trailingText)
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(hovered && !disabled ? AppleSurface.hoverFill : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { hovered = $0 }
    }
}

/// Soft iOS tinted capsule/rounded button (avoids harsh gray macOS bezel boxes).
struct SoftTintButton: View {
    let title: String
    var tint: Color = .accentColor
    var prominent: Bool = false
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.callout.weight(.medium))
                .foregroundStyle(prominent ? Color.white : tint)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(prominent ? tint : tint.opacity(0.12))
                )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1)
    }
}

struct StatusDot: View {
    let color: Color
    var size: CGFloat = 7

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
    }
}

struct SidebarCountBadge: View {
    let count: Int
    var color: Color = .secondary

    var body: some View {
        Text("\(count)")
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(color == .secondary ? Color.secondary : Color.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(
                Capsule()
                    .fill(color == .secondary ? Color.primary.opacity(0.08) : color)
            )
    }
}

struct StorageSegment: Identifiable {
    let id: String
    let label: String
    let bytes: Int64
    let color: Color
    var fillsBar: Bool = true
}

/// iOS / macOS Storage Settings segmented capacity bar.
struct SegmentedStorageBar: View {
    let segments: [StorageSegment]
    let total: Int64
    var height: CGFloat = 11
    var showLegend: Bool = true

    private var barSegments: [StorageSegment] {
        segments.filter { $0.fillsBar && $0.bytes > 0 }
    }

    private func widths(for availableWidth: CGFloat) -> [CGFloat] {
        let active = barSegments
        guard !active.isEmpty, availableWidth > 0 else { return [] }
        let denominator = max(Int64(1), total)
        let gap: CGFloat = active.count > 1 ? 2 : 0
        let maxUsable = max(0, availableWidth - gap * CGFloat(active.count - 1))
        var raw = active.map { segment -> CGFloat in
            let ratio = min(1.0, max(0.0, Double(segment.bytes) / Double(denominator)))
            return max(4, maxUsable * ratio)
        }
        let sum = raw.reduce(0, +)
        if sum > maxUsable, sum > 0 {
            let scale = maxUsable / sum
            raw = raw.map { $0 * scale }
        }
        return raw
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            GeometryReader { proxy in
                let width = max(0, proxy.size.width)
                let active = barSegments
                let segWidths = widths(for: width)
                let gap: CGFloat = active.count > 1 ? 2 : 0

                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.primary.opacity(0.08))

                    HStack(spacing: gap) {
                        ForEach(Array(active.enumerated()), id: \.element.id) { idx, segment in
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(segment.color)
                                .frame(width: segWidths[idx])
                        }
                    }
                    .frame(maxWidth: width, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
            }
            .frame(height: height)

            if showLegend {
                HStack(spacing: 16) {
                    ForEach(segments) { segment in
                        HStack(spacing: 5) {
                            Circle()
                                .fill(segment.color)
                                .frame(width: 7, height: 7)
                            Text(segment.label)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(formattedBytes(segment.bytes))
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                        }
                    }
                }
            }
        }
    }
}

struct KeyValueRow: View {
    let title: String
    let value: String
    var valueColor: Color = .secondary

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(title)
                .font(.body)
            Spacer(minLength: 16)
            Text(value)
                .font(.body)
                .monospacedDigit()
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .help(value)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }
}

/// Live running-app check banner inside sheets; uses graceful terminate() (equivalent to ⌘Q).
struct RunningAppCheckBanner: View {
    @ObservedObject var model: BridgeModel
    let app: BridgeApp
    @State private var isRunning = false
    @State private var quitRequested = false

    var body: some View {
        Group {
            if isRunning {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(.orange)
                    Text(quitRequested ? "等待 \(app.name) 退出…" : "\(app.name) 正在运行，需先退出")
                        .font(.callout.weight(.medium))
                    Spacer()
                    SoftTintButton(title: "退出应用", tint: .orange) {
                        quitRequested = model.requestQuitApp(app)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.orange.opacity(0.10))
                )
            }
        }
        .task(id: app.id) {
            while !Task.isCancelled {
                let running = model.isAppRunning(app)
                if running != isRunning {
                    isRunning = running
                    if !running { quitRequested = false }
                }
                try? await Task.sleep(nanoseconds: 800_000_000)
            }
        }
    }
}

struct InlineNoticeBanner: View {
    let icon: String
    let tint: Color
    let title: String
    var detail: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    var dismiss: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.medium))
                    .textSelection(.enabled)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            Spacer(minLength: 8)
            if let actionTitle, let action {
                SoftTintButton(title: actionTitle, tint: tint, prominent: true, action: action)
            }
            if let dismiss {
                Button(action: dismiss) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tint.opacity(0.09))
        )
    }
}

extension BridgeApp {
    var statusColor: Color {
        if incomplete || pending { return .orange }
        if migrated {
            if busy || statusCached { return .secondary }
            return mounted ? .green : .orange
        }
        return .secondary
    }

    var mountStatusText: String {
        if incomplete { return "待恢复" }
        if pending { return mounted ? "待验收" : "待验收 · 未挂载" }
        if migrated {
            if statusCached { return "核对中" }
            if busy { return "处理中" }
            return mounted ? "已挂载" : "未挂载"
        }
        return "本机"
    }
}
