import SwiftUI
import UsageCore

/// The popover under the menu bar item.
struct DetailsView: View {
    @ObservedObject var model: AppModel
    var openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            LimitRows(model: model)
            Problems(model: model)
            Divider()
            HStack(spacing: 12) {
                Text(model.updatedText).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Refresh", systemImage: "arrow.clockwise", action: model.refresh).disabled(model.isRefreshing)
                    .help("Check usage now")
                Button("Settings", systemImage: "gearshape", action: openSettings)
                    .help("Settings")
                Button("Quit", systemImage: "power") { NSApp.terminate(nil) }
                    .help("Quit Claude Usage Bar")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
        }
        .padding(16)
        .frame(width: 300)
    }
}

/// Every limit with its bar, reset and pace.
struct LimitRows: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if model.windows.isEmpty {
            Text(model.isRefreshing ? "Asking Claude Code…" : "No usage numbers yet").foregroundStyle(.secondary)
        }
        ForEach(model.windows.keys.sorted(by: WindowID.displayOrder), id: \.self) { id in
            if let window = model.windows[id] { row(id, window) }
        }
    }

    private func row(_ id: WindowID, _ window: UsageWindow) -> some View {
        let isExpired = window.isExpired(at: model.now)
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(id.title).fontWeight(.semibold)
                Spacer()
                Text(isExpired ? "–" : "\(Int(window.usedPercent.rounded()))% used").monospacedDigit()
            }
            ProgressView(value: isExpired ? 0 : min(window.usedPercent, 100), total: 100)
                .tint(tint(id, window))
            HStack {
                Text(timing(id, window, isExpired: isExpired))
                Spacer()
                if let pace = window.pace(at: model.now, duration: id.duration) {
                    Text(String(format: "%.1f× pace", pace)).help(WidgetKind.pace.help)
                }
            }
            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
        .opacity(model.isStale(window) ? 0.5 : 1)
    }

    /// The same color as in the menu bar, but the accent color where that has none of its own.
    private func tint(_ id: WindowID, _ window: UsageWindow) -> Color {
        let limit = model.settings.limits.first { $0.window == id } ?? LimitSettings(window: id)
        return NSColor(hex: limit.usageColor(at: window.usedPercent)).map { Color(nsColor: $0) } ?? .accentColor
    }

    private func timing(_ id: WindowID, _ window: UsageWindow, isExpired: Bool) -> String {
        if isExpired { return "Window reset, waiting for new numbers" }
        guard let left = window.timeLeft(at: model.now), let reset = window.resetsAt else { return "No reset time given" }
        let time = WidgetContent.timeLeft(left, duration: id.duration, format: .short)
        let clock = WidgetContent.clock(reset, now: model.now, locale: .current, timeZone: .current)
        return "\(time) left · resets \(clock)"
    }
}

struct Problems: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ForEach([model.refreshError, model.settingsError].compactMap { $0 }, id: \.self) { problem in
            Label(problem, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension AppModel {
    var updatedText: String {
        guard let newest = windows.values.map(\.updatedAt).max() else { return "" }
        let minutes = Int(now.timeIntervalSince(newest) / 60)
        let age = minutes < 1 ? "just now" : minutes < 60 ? "\(minutes)m ago" : "\(minutes / 60)h ago"
        return windows.values.contains(where: isStale) ? "Stale, last updated \(age)" : "Updated \(age)"
    }
}
