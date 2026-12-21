import ServiceManagement
import SwiftUI
import UsageCore

/// Laid out like the settings of the Stats app: a sidebar with one page per limit, and on each page
/// a switch, the widgets as small pictures to click and drag, and the options of the ones in use.
struct SettingsView: View {
    enum Page: Hashable {
        case dashboard
        case limit(WindowID)
        case app

        var title: String {
            switch self {
            case .dashboard: "Dashboard"
            case .limit(let id): id.title
            case .app: "App settings"
            }
        }
    }

    @ObservedObject var model: AppModel
    @State var page: Page = .dashboard

    static func makeWindow(model: AppModel, page: Page = .dashboard) -> NSWindow {
        let host = NSHostingController(rootView: SettingsView(model: model, page: page))
        // The page titles become the window's title, but only once the page changes for the first time.
        host.sceneBridgingOptions = [.title, .toolbars]
        let window = NSWindow(contentViewController: host)
        window.title = page.title
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 780, height: 600))
        window.center()
        return window
    }

    var body: some View {
        NavigationSplitView {
            sidebar.toolbar(removing: .sidebarToggle).navigationSplitViewColumnWidth(190)
        } detail: {
            detail.navigationTitle(page.title).frame(minWidth: 540, minHeight: 440)
        }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        List(selection: Binding(get: { page }, set: { page = $0 ?? page })) {
            Label("Dashboard", systemImage: "square.grid.3x3.fill").tag(Page.dashboard)
            Section("Limits") {
                ForEach(model.settings.limits) { limit in
                    Label(limit.window.title, systemImage: symbol(limit.window))
                        .opacity(limit.on ? 1 : 0.45)
                        .tag(Page.limit(limit.window))
                }
                .onMove { model.settings.limits.move(fromOffsets: $0, toOffset: $1) }
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 14) {
                Button("App settings", systemImage: "gearshape") { page = .app }
                    .foregroundStyle(page == .app ? Color.accentColor : .secondary)
                    .help("App settings: text size, updates, open at login")
                Button("Check usage now", systemImage: "arrow.clockwise", action: model.refresh).disabled(model.isRefreshing)
                    .help("Check usage now")
                Button("Quit", systemImage: "power") { NSApp.terminate(nil) }
                    .help("Quit Claude Usage Bar")
                Spacer()
            }
            .font(.system(size: 15))
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .padding(14)
        }
    }

    private func symbol(_ id: WindowID) -> String {
        id == .fiveHour ? "clock" : id == .weekly ? "calendar" : "sparkles"
    }

    // MARK: Pages

    @ViewBuilder private var detail: some View {
        switch page {
        case .dashboard:
            Dashboard(model: model)
        case .app:
            AppPage(model: model)
        case .limit(let id):
            if model.settings.limits.contains(where: { $0.window == id }) {
                LimitPage(model: model, limit: Binding(
                    get: { model.settings.limits.first { $0.window == id } ?? LimitSettings(window: id) },
                    set: { new in
                        if let index = model.settings.limits.firstIndex(where: { $0.window == id }) {
                            model.settings.limits[index] = new
                        }
                    }
                ))
                .id(id)
            } else {
                Text("This limit is no longer in the settings file.").foregroundStyle(.secondary)
            }
        }
    }
}

/// The real menu bar image, for when the item itself is hidden or far away.
private struct MenuBarPreview: View {
    @ObservedObject var model: AppModel

    var body: some View {
        AppKitImage(image: MenuBarRenderer(model: model).image())
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
    }
}

/// Draws with AppKit, so that the image's colors follow light and dark mode.
private struct AppKitImage: NSViewRepresentable {
    let image: NSImage

    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView()
        view.imageScaling = .scaleProportionallyDown
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateNSView(_ view: NSImageView, context: Context) {
        view.image = image
    }
}

// MARK: Dashboard

private struct Dashboard: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section("In your menu bar now") {
                MenuBarPreview(model: model)
                Text("To change it, pick a limit on the left. Drag the limits to change their order.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Usage") {
                LimitRows(model: model)
                Problems(model: model)
                LabeledContent(model.updatedText) {
                    Button(model.isRefreshing ? "Checking…" : "Check now", action: model.refresh).disabled(model.isRefreshing)
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: One limit

private struct LimitPage: View {
    @ObservedObject var model: AppModel
    @Binding var limit: LimitSettings

    var body: some View {
        Form {
            Section {
                Toggle("Show in the menu bar", isOn: $limit.on)
                if limit.on { MenuBarPreview(model: model) }
                WidgetPicker(renderer: MenuBarRenderer(model: model), limit: $limit)
            }
            Section("This limit") {
                TextField("Label text", text: $limit.label, prompt: Text("None"))
            }
            ForEach(limit.activeWidgets) { widget in
                Section {
                    WidgetOptions(widget: Binding(
                        get: { limit.widgets.first { $0.kind == widget.kind } ?? widget },
                        set: { limit.replaceOptions(with: $0) }
                    ), useRangesEverywhere: { model.settings.useColorRangesEverywhere($0) })
                } header: {
                    Text(widget.kind.title).help(widget.kind.help)
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// The widgets as pictures. Click one to add or remove it; drag the ones in use to reorder them.
struct WidgetPicker: View {
    let renderer: MenuBarRenderer
    @Binding var limit: LimitSettings

    @State private var frames: [WidgetKind: CGRect] = [:]
    @State private var drag: (kind: WidgetKind, location: CGPoint)?

    private static let space = "widgets in use"

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if limit.activeWidgets.isEmpty {
                caption("In use", "Nothing yet. Click a widget below to add it")
            } else {
                caption("In use", "Click to remove, drag to reorder")
            }
            FlowLayout(spacing: 8) {
                ForEach(limit.activeWidgets) { widget in
                    tile(widget)
                        .background(GeometryReader { geometry in
                            Color.clear.preference(key: Frames.self, value: [widget.kind: geometry.frame(in: .named(Self.space))])
                        })
                        .offset(dragOffset(widget.kind))
                        .zIndex(drag?.kind == widget.kind ? 1 : 0)
                        .gesture(dragGesture(widget.kind))
                        .contextMenu {
                            Button("Move left") { step(widget.kind, -1) }
                            Button("Move right") { step(widget.kind, 1) }
                            Button("Remove") { toggle(widget.kind) }
                        }
                }
            }
            .coordinateSpace(name: Self.space)
            .onPreferenceChange(Frames.self) { new in MainActor.assumeIsolated { frames = new } }

            if !limit.inactiveWidgets.isEmpty {
                Divider()
                caption("Not in use", "Click to add")
                FlowLayout(spacing: 8) {
                    ForEach(limit.inactiveWidgets) { tile($0) }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func caption(_ title: String, _ hint: String) -> some View {
        HStack(spacing: 6) {
            Text(title).fontWeight(.medium)
            Text(hint).foregroundStyle(.secondary)
        }
        .font(.callout)
    }

    private func tile(_ widget: BarWidget) -> some View {
        let image = renderer.image(of: widget, in: limit)
        return VStack(spacing: 3) {
            AppKitImage(image: image)
                .frame(width: image.size.width, height: image.size.height)
                .saturation(widget.on ? 1 : 0)
                .opacity(widget.on ? 1 : 0.55)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .frame(minWidth: 56)
                .background(.background.opacity(widget.on ? 1 : 0.4), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(widget.on ? Color.accentColor : .secondary.opacity(0.35), lineWidth: widget.on ? 1.5 : 1))
            Text(widget.kind.title).font(.caption).foregroundStyle(widget.on ? .primary : .secondary)
        }
        .fixedSize()
        .contentShape(Rectangle())
        .onTapGesture { toggle(widget.kind) }
        .help(widget.kind.help)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(widget.kind.title)
        .accessibilityValue(widget.on ? "In use" : "Not in use")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { toggle(widget.kind) }
    }

    private func toggle(_ kind: WidgetKind) {
        withAnimation(.snappy(duration: 0.2)) { limit.toggle(kind) }
    }

    private func step(_ kind: WidgetKind, _ distance: Int) {
        guard let place = limit.activeWidgets.firstIndex(where: { $0.kind == kind }) else { return }
        withAnimation(.snappy(duration: 0.2)) { limit.move(kind, to: place + distance) }
    }

    // MARK: Dragging

    private func dragGesture(_ kind: WidgetKind) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(Self.space))
            .onChanged { value in
                drag = (kind, value.location)
                guard let place = newPlace(for: kind, at: value.location) else { return }
                withAnimation(.snappy(duration: 0.2)) { limit.move(kind, to: place) }
            }
            .onEnded { _ in withAnimation(.snappy(duration: 0.2)) { drag = nil } }
    }

    /// The dragged tile takes another tile's place once the pointer passes that tile's middle.
    /// Reacting at the edge instead would make a wide and a narrow tile swap back and forth.
    private func newPlace(for kind: WidgetKind, at location: CGPoint) -> Int? {
        let order = limit.activeWidgets.map(\.kind)
        guard let from = order.firstIndex(of: kind),
              let to = order.firstIndex(where: { frames[$0]?.contains(location) ?? false }), to != from,
              let target = frames[order[to]], let own = frames[kind] else { return nil }
        let isOnAnotherLine = abs(target.midY - own.midY) > 1
        let isPastMiddle = to > from ? location.x > target.midX : location.x < target.midX
        return isOnAnotherLine || isPastMiddle ? to : nil
    }

    private func dragOffset(_ kind: WidgetKind) -> CGSize {
        guard let drag, drag.kind == kind, let frame = frames[kind] else { return .zero }
        return CGSize(width: drag.location.x - frame.midX, height: drag.location.y - frame.midY)
    }

    private struct Frames: PreferenceKey {
        static let defaultValue: [WidgetKind: CGRect] = [:]
        static func reduce(value: inout [WidgetKind: CGRect], nextValue: () -> [WidgetKind: CGRect]) {
            value.merge(nextValue()) { $1 }
        }
    }
}

/// Left to right, then on to the next line.
private struct FlowLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let places = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(
            width: proposal.width ?? places.map(\.maxX).max() ?? 0,
            height: places.map(\.maxY).max() ?? 0
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, place) in zip(subviews, arrange(subviews, width: bounds.width)) {
            subview.place(at: CGPoint(x: bounds.minX + place.minX, y: bounds.minY + place.minY), proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0
        return subviews.map { subview in
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += lineHeight + spacing
                lineHeight = 0
            }
            defer {
                x += size.width + spacing
                lineHeight = max(lineHeight, size.height)
            }
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
    }
}

private struct WidgetOptions: View {
    @Binding var widget: BarWidget
    let useRangesEverywhere: (ColorRanges) -> Void
    @State private var showsRanges = false

    var body: some View {
        if widget.kind.showsUsage {
            Picker("Shows", selection: $widget.direction) {
                Text("Used").tag(UsageDirection.used)
                Text("Left").tag(UsageDirection.left)
            }
        }
        if widget.kind == .timeLeft {
            Picker("Format", selection: $widget.timeFormat) {
                ForEach(TimeFormat.allCases, id: \.self) { Text($0.example).tag($0) }
            }
        }
        if widget.kind == .pace {
            Picker("Format", selection: $widget.paceFormat) {
                ForEach(PaceFormat.allCases, id: \.self) { Text($0.example).tag($0) }
            }
        }
        if widget.kind.isBar {
            LabeledContent("Length") {
                WholeSlider(value: $widget.width, range: 10...120)
                Text("\(Int(widget.width)) pt").monospacedDigit().frame(width: 56, alignment: .trailing)
            }
        }
        ColorMenu(title: "Color", color: $widget.color, automatic: automaticColorTitle)
        if widget.color == BarWidget.automaticColor, widget.kind != .label {
            // Closed until needed: the band already shows the ranges, and most pages have several widgets.
            DisclosureGroup(isExpanded: $showsRanges) {
                ColorRangesEditor(ranges: $widget.colorRanges, scale: widget.colorScale)
                if widget.kind.followsUsage {
                    LabeledContent("Use these colors for every widget") {
                        Button("Apply to all") { useRangesEverywhere(widget.colorRanges) }
                    }
                }
            } label: {
                HStack(spacing: 16) {
                    Text("Color ranges")
                    ColorBand(ranges: widget.colorRanges, scale: widget.colorScale)
                }
                .contentShape(Rectangle())
                .onTapGesture { withAnimation { showsRanges.toggle() } }
            }
        }
        if widget.kind != .label { Toggle("Label above", isOn: $widget.labelAbove) }
    }

    private var automaticColorTitle: String {
        switch widget.kind {
        case .label: "Dimmed"
        case .pace: "Changes with pace"
        default: "Changes with usage"
        }
    }
}

/// One row per range: where it starts, its color, and buttons to split or remove it.
private struct ColorRangesEditor: View {
    @Binding var ranges: ColorRanges
    let scale: Double

    var body: some View {
        ForEach(ranges.ranges.indices, id: \.self) { index in
            HStack(spacing: 10) {
                Text(title(index)).monospacedDigit().frame(width: 88, alignment: .leading)
                if index == 0 {
                    Spacer()
                } else {
                    WholeSlider(value: Binding(
                        get: { ranges.ranges.indices.contains(index) ? ranges.ranges[index].from : 0 },
                        set: { ranges.setStart($0, at: index, scale: scale) }
                    ), range: 0...scale)
                    .help("Where this color starts")
                }
                ColorMenu(title: "Color from \(Int(ranges.ranges[index].from))%", color: Binding(
                    get: { ranges.ranges.indices.contains(index) ? ranges.ranges[index].color : BarWidget.plainColor },
                    set: { ranges.setColor($0, at: index) }
                ))
                .labelsHidden()
                .fixedSize()
                .frame(width: 170, alignment: .trailing)
                Button("Split this range in two", systemImage: "plus") { ranges.split(index, scale: scale) }
                    .disabled(!ranges.canSplit(index, scale: scale))
                    .help("Split this range in two")
                Button("Remove this range", systemImage: "minus") { ranges.remove(index) }
                    .disabled(ranges.ranges.count == 1)
                    .help("Remove this range")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .padding(.vertical, 4)
        }
    }

    private func title(_ index: Int) -> String {
        let from = Int(ranges.ranges[index].from)
        guard index + 1 < ranges.ranges.count else { return "\(from)% and up" }
        return "\(from)–\(Int(ranges.ranges[index + 1].from))%"
    }
}

/// All the ranges side by side, to see them at a glance.
private struct ColorBand: View {
    let ranges: ColorRanges
    let scale: Double

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                ForEach(ranges.ranges.indices, id: \.self) { index in
                    let length = max(ranges.end(of: index, scale: scale) - ranges.ranges[index].from, 0)
                    Color(nsColor: NSColor(hex: ranges.ranges[index].color) ?? .labelColor)
                        .frame(width: geometry.size.width * min(length / scale, 1))
                }
            }
        }
        .frame(height: 8)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

/// A menu of colors by name, with a color well for any other color.
private struct ColorMenu: View {
    let title: String
    @Binding var color: String
    /// The name of the "auto" choice, where there is one.
    var automatic: String?

    private static let custom = "custom"
    private static let presets = [
        ("White", "#FFFFFF"), ("Gray", "#98989D"), ("Blue", "#0A84FF"), ("Green", "#30D158"), ("Yellow", "#FFD60A"),
        ("Orange", "#FF9F0A"), ("Red", "#FF453A"), ("Pink", "#FF375F"), ("Purple", "#BF5AF2"),
    ]

    var body: some View {
        HStack {
            Picker(title, selection: Binding(get: { choice }, set: { choose($0) })) {
                if let automatic { Text(automatic).tag(BarWidget.automaticColor) }
                Text("Same as the menu bar").tag(BarWidget.plainColor)
                Divider()
                ForEach(Self.presets, id: \.1) { preset in
                    Label { Text(preset.0) } icon: { Image(nsImage: Self.swatch(preset.1)) }
                        .labelStyle(.titleAndIcon)
                        .tag(preset.1)
                }
                Divider()
                Text("Custom").tag(Self.custom)
            }
            if choice == Self.custom {
                ColorPicker("Custom color", selection: Binding(
                    get: { Color(nsColor: NSColor(hex: color) ?? .labelColor) },
                    set: { color = NSColor($0).hex }
                ), supportsOpacity: false)
                .labelsHidden()
            }
        }
    }

    private var choice: String {
        let named = (automatic == nil ? [] : [BarWidget.automaticColor]) + [BarWidget.plainColor] + Self.presets.map(\.1)
        return named.contains(color) ? color : Self.custom
    }

    private func choose(_ new: String) {
        color = new == Self.custom ? "#64D2FF" : new
    }

    private static func swatch(_ hex: String) -> NSImage {
        NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
            let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
            (NSColor(hex: hex) ?? .labelColor).setFill()
            circle.fill()
            NSColor.gray.withAlphaComponent(0.5).setStroke()
            circle.stroke()
            return true
        }
    }
}

// MARK: App settings

private struct AppPage: View {
    @ObservedObject var model: AppModel
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginProblem: String?
    @State private var asksToReset = false

    var body: some View {
        Form {
            Section("Menu bar") {
                slider("Text size", $model.settings.fontSize, 8...16, unit: "pt")
                Toggle("Bold text", isOn: $model.settings.boldText)
                slider("Space between widgets", $model.settings.spacing, 0...40, unit: "pt")
                Toggle("Line between limits", isOn: $model.settings.lineBetweenLimits)
            }
            Section("Updates") {
                slider("Check every", $model.settings.refreshMinutes, 1...60, unit: "min")
                slider("Mark as stale after", $model.settings.staleAfterMinutes, 2...120, unit: "min")
                Toggle("Also use live numbers from Claude Code's status line", isOn: $model.settings.useStatusLine)
                TextField("Path to claude", text: $model.settings.claudePath, prompt: Text(detectedPath))
            }
            Section("App") {
                Toggle("Open at login", isOn: Binding(get: { opensAtLogin }, set: { setOpensAtLogin($0) }))
                if let loginProblem { Text(loginProblem).font(.caption).foregroundStyle(.orange) }
                LabeledContent("Settings file") {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([model.settingsFile]) }
                }
                LabeledContent("Start over") {
                    Button("Reset all settings…", role: .destructive) { asksToReset = true }
                }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Reset all settings to the defaults?", isPresented: $asksToReset) {
            Button("Reset", role: .destructive, action: model.resetSettings)
        }
    }

    private var detectedPath: String {
        (try? ClaudeCLI.locate(customPath: "")) ?? "Not found, type a path"
    }

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, unit: String) -> some View {
        LabeledContent(title) {
            WholeSlider(value: value, range: range)
            Text("\(Int(value.wrappedValue)) \(unit)").monospacedDigit().frame(width: 56, alignment: .trailing)
        }
    }

    private func setOpensAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginProblem = nil
        } catch {
            loginProblem = error.localizedDescription
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}

// MARK: Shared rows

/// A slider for whole numbers, without the tick marks that `step:` draws.
private struct WholeSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>

    var body: some View {
        Slider(value: Binding(get: { value }, set: { new in
            if new.rounded() != value { value = new.rounded() }
        }), in: range)
    }
}
