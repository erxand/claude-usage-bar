import AppKit
import SwiftUI
import UsageCore

/// `ClaudeUsageBar --doc-images docs` draws the pictures for the README. The menu bar item, the dropdown and the
/// settings page are the app's own views with invented numbers. The desktop and window around them are drawn here.
@MainActor
enum DocImages {
    /// Drawn at this scale on any display, so the pictures are as sharp as on a Retina screen, or sharper.
    private static let scale: CGFloat = 3

    /// A fixed time, so that the clock, the resets and the time left always agree.
    private static let now = Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 14, minute: 5))!

    static func write(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try png(desktop, folder, "hero")
        try png(looks, folder, "looks")
        try png(settings, folder, "settings")
    }

    // MARK: Pictures

    private static var desktop: some View {
        let model = model([
            LimitSettings(window: .fiveHour, widgets: [on(.label), on(.ring), on(.percent), on(.timeLeft)]),
            LimitSettings(window: .weekly, widgets: [on(.label), on(.ring), on(.percent), on(.timeLeft) { $0.timeFormat = .largest }]),
        ])
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 16) {
                Item(image: MenuBarRenderer(model: model).image())
                    .padding(.horizontal, 8)
                    .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 5))
                Spacer(minLength: 0)
                Image(systemName: "battery.75percent")
                Image(systemName: "wifi")
                Image(systemName: "magnifyingglass")
                Image(systemName: "switch.2")
                Text(now.formatted(.dateTime.weekday().month().day()) + "  " + now.formatted(date: .omitted, time: .shortened))
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white)
            .padding(.leading, 92)
            .padding(.trailing, 14)
            .frame(height: 30)
            .background(.black.opacity(0.35))
            DetailsView(model: model) {}
                .background(Color(white: 0.13), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
                .padding(.leading, 92)
            Spacer(minLength: 0)
        }
        .frame(width: 640, height: 350)
        .background(wallpaper)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private static var looks: some View {
        VStack(alignment: .leading, spacing: 10) {
            look(AppSettings.defaultLimits)
            look([
                LimitSettings(window: .fiveHour, widgets: [on(.ring), on(.timeLeft) { $0.timeFormat = .colon }]),
                LimitSettings(window: .weekly, widgets: [on(.ring), on(.timeLeft) { $0.timeFormat = .largest }]),
            ])
            look([
                LimitSettings(window: .fiveHour, widgets: [on(.bar) { $0.labelAbove = true }]),
                LimitSettings(window: .weekly, widgets: [on(.bar) { $0.labelAbove = true; $0.color = "#30D158" }]),
                LimitSettings(window: .weeklyModel("Fable"), widgets: [on(.bar) { $0.labelAbove = true }]),
            ])
            look([
                LimitSettings(window: .fiveHour, widgets: [
                    on(.ring), on(.percent) { $0.labelAbove = true }, on(.timeLeft) { $0.labelAbove = true; $0.timeFormat = .colon },
                ]),
                LimitSettings(window: .weekly, widgets: [on(.label), on(.percent), on(.pace), on(.resetTime) { $0.color = BarWidget.plainColor }]),
            ])
        }
        .padding(20)
        .background(wallpaper)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private static func look(_ limits: [LimitSettings]) -> some View {
        Item(image: MenuBarRenderer(model: model(limits)).image())
            .padding(.horizontal, 14)
            .frame(height: 30)
            .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 7))
    }

    /// The page is the real one. The sidebar and title bar are copies, because macOS only draws those in a visible window.
    private static var settings: some View {
        let limits = [
            LimitSettings(window: .fiveHour, widgets: [on(.label), on(.ring), on(.timeLeft)]),
            LimitSettings(window: .weekly, widgets: [on(.label), on(.ring), on(.timeLeft) { $0.timeFormat = .largest }]),
            LimitSettings(window: .weeklyModel("Fable"), on: false),
        ]
        let model = model(limits)
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 9) {
                    ForEach([Color(red: 1, green: 0.37, blue: 0.34), Color(red: 1, green: 0.74, blue: 0.18), Color(red: 0.16, green: 0.79, blue: 0.25)], id: \.self) {
                        Circle().fill($0).frame(width: 14, height: 14)
                    }
                }
                .padding(.top, 9).padding(.bottom, 20)
                row("Dashboard", "square.grid.3x3.fill")
                Text("Limits").font(.system(size: 11, weight: .bold)).foregroundStyle(.tertiary).padding(.leading, 4).padding(.top, 14).padding(.bottom, 4)
                ForEach(limits) { limit in
                    row(limit.window.title, SettingsView.symbol(limit.window))
                        .opacity(limit.on ? 1 : 0.45)
                        .background(.white.opacity(limit.window == .fiveHour ? 0.15 : 0), in: RoundedRectangle(cornerRadius: 7))
                }
                Spacer()
                AppButtons(model: model, settingsTip: "") {}.font(.system(size: 15)).padding(.horizontal, 4).padding(.vertical, 14)
            }
            .padding(.horizontal, 10)
            .frame(width: 190)
            .background(Color(white: 0.165))
            VStack(alignment: .leading, spacing: 0) {
                Text("5-hour").font(.system(size: 13, weight: .bold)).foregroundStyle(.secondary).padding(.leading, 15).padding(.top, 9)
                LimitPage(model: model, limit: .constant(limits[0]))
                    .scrollContentBackground(.hidden).scrollDisabled(true).toggleStyle(PictureSwitch())
            }
            .frame(width: 590)
            .background(Color(white: 0.12))
        }
        .frame(width: 780, height: 745)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.2), lineWidth: 0.5))
        .environment(\.controlActiveState, .key)
    }

    private static func row(_ title: String, _ symbol: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 15)).foregroundStyle(Color.accentColor).frame(width: 20)
            Text(title).font(.system(size: 13, weight: .medium))
            Spacer()
        }
        .padding(.horizontal, 9)
        .frame(width: 170, height: 32)
    }

    private static var wallpaper: some View {
        LinearGradient(
            colors: [Color(red: 0.16, green: 0.20, blue: 0.42), Color(red: 0.45, green: 0.27, blue: 0.50), Color(red: 0.85, green: 0.47, blue: 0.36)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
    }

    // MARK: Invented numbers

    private static func model(_ limits: [LimitSettings]) -> AppModel {
        let model = AppModel(folder: FileManager.default.temporaryDirectory.appending(path: "claude-usage-bar-doc-images"))
        let week = now.addingTimeInterval(4.2 * 86400)
        model.loadSample([
            .fiveHour: UsageWindow(usedPercent: 78, resetsAt: now.addingTimeInterval(2 * 3600 + 14 * 60), updatedAt: now),
            .weekly: UsageWindow(usedPercent: 41, resetsAt: week, updatedAt: now),
            .weeklyModel("Fable"): UsageWindow(usedPercent: 93, resetsAt: week, updatedAt: now),
        ], limits: limits, now: now)
        return model
    }

    private static func on(_ kind: WidgetKind, _ change: (inout BarWidget) -> Void = { _ in }) -> BarWidget {
        var widget = BarWidget(kind, on: true)
        change(&widget)
        return widget
    }

    // MARK: Drawing

    private static func png(_ content: some View, _ folder: URL, _ name: String) throws {
        let view = NSHostingView(rootView: content.environment(\.colorScheme, .dark))
        view.frame = NSRect(origin: .zero, size: view.fittingSize)
        let window = SharpWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.scale = scale
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.contentView = view
        try save(view, folder, name)
    }

    private static func save(_ view: NSView, _ folder: URL, _ name: String) throws {
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * scale), pixelsHigh: Int(view.bounds.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ) else { return }
        bitmap.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "\(name).png"))
    }

    /// The macOS switch stays gray in a window that isn't visible, even when it is on.
    private struct PictureSwitch: ToggleStyle {
        func makeBody(configuration: Configuration) -> some View {
            LabeledContent {
                Capsule().fill(configuration.isOn ? Color.accentColor : .white.opacity(0.13))
                    .frame(width: 36, height: 16)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Capsule().fill(.white).frame(width: 22, height: 13).padding(1.5)
                    }
            } label: {
                configuration.label
            }
        }
    }

    private struct Item: View {
        let image: NSImage
        var body: some View { Image(nsImage: image) }
    }
}

/// A window that is never shown. It draws as on a sharp display, and as the active window, whatever the real state is.
private final class SharpWindow: NSWindow {
    var scale: CGFloat = 2
    override var backingScaleFactor: CGFloat { scale }
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    @objc(_hasActiveAppearance) var drawsAsActive: Bool { true }
    @objc(_hasKeyAppearance) var drawsAsKey: Bool { true }
}
