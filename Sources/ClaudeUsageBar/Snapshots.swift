import AppKit
import SwiftUI
import UsageCore

/// `ClaudeUsageBar --snapshots FOLDER` draws the app with invented numbers into PNG files,
/// to check its looks without touching the real menu bar.
@MainActor
enum Snapshots {
    static func write(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let now = Date()
        let model = AppModel(folder: folder)

        model.loadSample(sample(now, updated: now), pieces: AppSettings.defaultPieces, now: now)
        try png(menuBar(model, .darkAqua), folder, "menubar-default-dark")
        try png(menuBar(model, .aqua), folder, "menubar-default-light")
        try png(view(DetailsView(model: model) {}, width: 300), folder, "popover")
        try png(view(SettingsView(model: model), width: 720, height: 680), folder, "settings")
        try png(view(SettingsView(model: model, tab: .general), width: 720, height: 680), folder, "settings-general")

        model.loadSample(sample(now, updated: now), pieces: showcase, now: now)
        try png(menuBar(model, .darkAqua), folder, "menubar-showcase-dark")
        try png(menuBar(model, .aqua), folder, "menubar-showcase-light")

        model.loadSample(sample(now, updated: now.addingTimeInterval(-7300)), pieces: AppSettings.defaultPieces, now: now)
        try png(menuBar(model, .darkAqua), folder, "menubar-stale-dark")
        try png(view(DetailsView(model: model) {}, width: 300), folder, "popover-stale")

        model.loadSample([:], pieces: AppSettings.defaultPieces, now: now)
        try png(menuBar(model, .darkAqua), folder, "menubar-empty-dark")
    }

    private static func sample(_ now: Date, updated: Date) -> [WindowID: UsageWindow] {
        [
            .fiveHour: UsageWindow(usedPercent: 78, resetsAt: now.addingTimeInterval(2.24 * 3600), updatedAt: updated),
            .weekly: UsageWindow(usedPercent: 41, resetsAt: now.addingTimeInterval(4.47 * 86400), updatedAt: updated),
            .weeklyModel("Fable"): UsageWindow(usedPercent: 93, resetsAt: now.addingTimeInterval(4.47 * 86400), updatedAt: updated),
        ]
    }

    private static var showcase: [Piece] {
        func piece(_ kind: PieceKind, _ window: WindowID, _ change: (inout Piece) -> Void) -> Piece {
            var piece = Piece(kind: kind)
            piece.window = window
            change(&piece)
            return piece
        }
        return [
            piece(.usage, .fiveHour) { $0.style = .ring },
            piece(.usage, .fiveHour) { $0.label = "5H"; $0.labelPosition = .top; $0.bold = true },
            piece(.timeLeft, .fiveHour) { $0.label = "LEFT"; $0.labelPosition = .top; $0.timeFormat = .colon },
            piece(.divider, .fiveHour) { _ in },
            piece(.usage, .weekly) { $0.style = .bar; $0.label = "wk"; $0.color = "#30D158" },
            piece(.timeLeft, .weekly) { $0.style = .bar; $0.label = "TIME"; $0.labelPosition = .top; $0.width = 30 },
            piece(.pace, .weekly) { _ in },
            piece(.divider, .fiveHour) { $0.label = "•" },
            piece(.usage, .weeklyModel("Fable")) { $0.label = "Fable" },
            piece(.resetTime, .weekly) { _ in },
        ]
    }

    private static func menuBar(_ model: AppModel, _ appearance: NSAppearance.Name) -> NSView {
        let image = MenuBarRenderer(model: model).image()
        let view = NSImageView(frame: NSRect(x: 0, y: 0, width: image.size.width + 24, height: 30))
        view.image = image
        view.appearance = NSAppearance(named: appearance)
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor(white: appearance == .aqua ? 0.92 : 0.16, alpha: 1).cgColor
        return view
    }

    private static func view(_ content: some View, width: CGFloat, height: CGFloat? = nil) -> NSView {
        let view = NSHostingView(rootView: content.background(Color(nsColor: .windowBackgroundColor)))
        view.frame = NSRect(x: 0, y: 0, width: width, height: height ?? view.fittingSize.height)
        return view
    }

    private static func png(_ view: NSView, _ folder: URL, _ name: String) throws {
        // Views only lay out and draw fully inside a window; this one is never shown.
        let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width) * 2, pixelsHigh: Int(view.bounds.height) * 2,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ) else { return }
        bitmap.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "\(name).png"))
    }
}
