import SwiftUI

/// The row of icons in both the popover and the settings sidebar, so that the two always match.
struct AppButtons: View {
    @ObservedObject var model: AppModel
    let settingsTip: String
    var settingsAreOpen = false
    let openSettings: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Button("Settings", systemImage: "gearshape", action: openSettings)
                .foregroundStyle(settingsAreOpen ? Color.accentColor : .secondary)
                .help(settingsTip)
            Button("Check usage now", systemImage: "arrow.clockwise", action: model.refresh)
                .disabled(model.isRefreshing)
                .help("Check usage now")
            Button("Quit", systemImage: "power") { NSApp.terminate(nil) }
                .help("Quit Claude Usage Bar")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }
}
