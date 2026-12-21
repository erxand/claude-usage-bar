import SwiftUI
import UsageCore

/// The popover under the menu bar item.
struct DetailsView: View {
    @ObservedObject var model: AppModel
    var openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if model.windows.isEmpty {
                Text(model.isRefreshing ? "Asking Claude Code…" : "No usage numbers yet").foregroundStyle(.secondary)
            }
            ForEach(model.windows.keys.sorted(by: WindowID.displayOrder), id: \.self) { id in
                if let window = model.windows[id] { row(id, window) }
            }
            if let error = model.refreshError { problem(error) }
            if let error = model.settingsError { problem(error) }
            Divider()
            HStack(spacing: 12) {
                Text(updated).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Refresh", systemImage: "arrow.clockwise", action: model.refresh).disabled(model.isRefreshing)
                Button("Settings", systemImage: "gearshape", action: openSettings)
                Button("Quit", systemImage: "power") { NSApp.terminate(nil) }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
        }
        .padding(16)
        .frame(width: 300)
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
                .tint(window.usedPercent >= 90 ? .red : window.usedPercent >= 75 ? .orange : .accentColor)
            HStack {
                Text(timing(id, window, isExpired: isExpired))
                Spacer()
                if let pace = window.pace(at: model.now, duration: id.duration) {
                    Text(String(format: "%.1f× pace", pace))
                        .help("1.0× would use exactly the whole limit by the reset")
                }
            }
            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
        .opacity(model.isStale(window) ? 0.5 : 1)
    }

    private func timing(_ id: WindowID, _ window: UsageWindow, isExpired: Bool) -> String {
        if isExpired { return "Window reset, waiting for new numbers" }
        guard let left = window.timeLeft(at: model.now), let reset = window.resetsAt else { return "No reset time given" }
        let time = PieceContent.timeLeft(left, duration: id.duration, format: .short)
        let clock = PieceContent.clock(reset, now: model.now, locale: .current, timeZone: .current)
        return "\(time) left · resets \(clock)"
    }

    private func problem(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.caption)
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var updated: String {
        guard let newest = model.windows.values.map(\.updatedAt).max() else { return "" }
        let minutes = Int(model.now.timeIntervalSince(newest) / 60)
        let age = minutes < 1 ? "just now" : minutes < 60 ? "\(minutes)m ago" : "\(minutes / 60)h ago"
        let isStale = model.windows.values.contains(where: model.isStale)
        return isStale ? "Stale, last updated \(age)" : "Updated \(age)"
    }
}
