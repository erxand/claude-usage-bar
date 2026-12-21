import ServiceManagement
import SwiftUI
import UsageCore

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @State private var selection: UUID?
    @State private var tab: Tab

    enum Tab: String, CaseIterable {
        case pieces = "Menu bar"
        case general = "General"
    }

    init(model: AppModel, tab: Tab = .pieces) {
        self.model = model
        _tab = State(initialValue: tab)
        _selection = State(initialValue: model.settings.pieces.first?.id)
    }

    var body: some View {
        VStack(spacing: 0) {
            preview
            if let error = model.settingsError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange).font(.callout).padding(.horizontal).padding(.top, 10)
            }
            Picker("Section", selection: $tab) {
                ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .padding(.top, 12)
            switch tab {
            case .pieces: PiecesTab(model: model, selection: $selection)
            case .general: GeneralTab(model: model)
            }
        }
        .frame(minWidth: 680, minHeight: 600)
    }

    private var preview: some View {
        HStack(spacing: 0) {
            MenuBarPreview(model: model, appearance: .darkAqua).background(Color(white: 0.16))
            MenuBarPreview(model: model, appearance: .aqua).background(Color(white: 0.92))
        }
        .frame(height: 44)
    }
}

/// The real menu bar image, on a light or dark background.
private struct MenuBarPreview: NSViewRepresentable {
    @ObservedObject var model: AppModel
    let appearance: NSAppearance.Name

    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView()
        view.imageScaling = .scaleProportionallyDown
        view.appearance = NSAppearance(named: appearance)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateNSView(_ view: NSImageView, context: Context) {
        view.image = MenuBarRenderer(model: model).image()
    }
}

// MARK: Menu bar tab

private struct PiecesTab: View {
    @ObservedObject var model: AppModel
    @Binding var selection: UUID?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 6) {
                List(selection: $selection) {
                    ForEach(model.settings.pieces) { Text($0.title).tag($0.id) }
                        .onMove { model.settings.pieces.move(fromOffsets: $0, toOffset: $1) }
                }
                .listStyle(.bordered)
                .onDeleteCommand(perform: remove)
                HStack {
                    Menu("Add") {
                        ForEach(PieceKind.allCases, id: \.self) { kind in Button(kind.title) { add(kind) } }
                    }
                    .fixedSize()
                    Button("Duplicate", action: duplicate).disabled(selectedIndex == nil)
                    Spacer()
                    Button("Remove", action: remove).disabled(selectedIndex == nil)
                }
                Text("Drag to reorder.").font(.caption).foregroundStyle(.secondary)
            }
            .frame(width: 250)

            if let index = selectedIndex {
                PieceEditor(piece: $model.settings.pieces[index], knownWindows: Array(model.windows.keys))
                    .id(model.settings.pieces[index].id)
            } else {
                Text("Pick a piece to change it, or add one.")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(12)
    }

    private var selectedIndex: Int? { model.settings.pieces.firstIndex { $0.id == selection } }

    private func add(_ kind: PieceKind) {
        insert(Piece(kind: kind))
    }

    private func duplicate() {
        guard let index = selectedIndex else { return }
        var copy = model.settings.pieces[index]
        copy.id = UUID()
        insert(copy)
    }

    private func insert(_ piece: Piece) {
        model.settings.pieces.insert(piece, at: selectedIndex.map { $0 + 1 } ?? model.settings.pieces.count)
        selection = piece.id
    }

    private func remove() {
        guard let index = selectedIndex else { return }
        // Move the selection first: the editor holds a binding to the piece that goes away.
        let next = model.settings.pieces.indices.contains(index + 1) ? index + 1 : index - 1
        selection = model.settings.pieces.indices.contains(next) ? model.settings.pieces[next].id : nil
        model.settings.pieces.remove(at: index)
    }
}

private struct PieceEditor: View {
    @Binding var piece: Piece
    let knownWindows: [WindowID]

    var body: some View {
        Form {
            Section {
                Picker("Shows", selection: $piece.kind) {
                    ForEach(PieceKind.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if piece.kind != .divider {
                    Picker("Limit", selection: $piece.window) {
                        ForEach(windowChoices, id: \.self) { Text($0.title).tag($0) }
                    }
                }
                kindOptions
            }
            Section("Look") {
                if piece.kind.hasFraction {
                    Picker("Style", selection: $piece.style) {
                        Text("Text").tag(PieceStyle.text)
                        Text("Bar").tag(PieceStyle.bar)
                        Text("Ring").tag(PieceStyle.ring)
                    }
                    .pickerStyle(.segmented)
                }
                TextField(piece.kind == .divider ? "Text instead of a line" : "Label", text: $piece.label, prompt: Text("None"))
                if piece.kind != .divider, !piece.label.isEmpty {
                    Picker("Label position", selection: $piece.labelPosition) {
                        Text("Left").tag(LabelPosition.left)
                        Text("Top").tag(LabelPosition.top)
                    }
                    .pickerStyle(.segmented)
                }
                if !(piece.kind.hasFraction && piece.style == .ring) {
                    LabeledContent("Width") {
                        WholeSlider(value: $piece.width, range: 0...120)
                        Text(piece.width == 0 ? "Auto" : "\(Int(piece.width))").monospacedDigit().frame(width: 36)
                    }
                }
                if showsText { Toggle("Bold", isOn: $piece.bold) }
            }
            Section("Color") {
                HexColorRow(title: "Color", hex: $piece.color, automatic: "Match the menu bar")
                if piece.kind != .divider {
                    Toggle("Change color as \(piece.kind == .pace ? "pace" : "usage") rises", isOn: $piece.colorByLevel)
                    if piece.colorByLevel {
                        threshold("Warning at", $piece.warnAt)
                        HexColorRow(title: "Warning color", hex: $piece.warnColor)
                        threshold("Critical at", $piece.criticalAt)
                        HexColorRow(title: "Critical color", hex: $piece.criticalColor)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var showsText: Bool { !piece.kind.hasFraction || piece.style == .text }

    /// What Claude Code reported, plus the usual two and whatever this piece already uses.
    private var windowChoices: [WindowID] {
        Set(knownWindows + [.fiveHour, .weekly, piece.window]).sorted(by: WindowID.displayOrder)
    }

    @ViewBuilder private var kindOptions: some View {
        switch piece.kind {
        case .usage:
            Picker("Count", selection: $piece.direction) {
                Text("Used").tag(UsageDirection.used)
                Text("Left").tag(UsageDirection.left)
            }
            .pickerStyle(.segmented)
        case .timeLeft where piece.style == .text:
            Picker("Format", selection: $piece.timeFormat) {
                ForEach(TimeFormat.allCases, id: \.self) { Text($0.example).tag($0) }
            }
        case .pace:
            Picker("Format", selection: $piece.paceFormat) {
                ForEach(PaceFormat.allCases, id: \.self) { Text($0.example).tag($0) }
            }
            Text("Your usage compared with spending the limit evenly. Above 1.0× you run out before the reset.")
                .font(.caption).foregroundStyle(.secondary)
        case .timeLeft, .resetTime, .divider:
            EmptyView()
        }
    }

    private func threshold(_ title: String, _ value: Binding<Double>) -> some View {
        LabeledContent(title) {
            WholeSlider(value: value, range: piece.kind == .pace ? 50...300 : 0...100)
            Text("\(Int(value.wrappedValue))%").monospacedDigit().frame(width: 44)
        }
    }
}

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

private struct HexColorRow: View {
    let title: String
    @Binding var hex: String
    /// Set for a color that can be left to the menu bar.
    var automatic: String?

    var body: some View {
        if let automatic {
            Toggle(automatic, isOn: Binding(get: { hex.isEmpty }, set: { hex = $0 ? "" : "#0A84FF" }))
        }
        if automatic == nil || !hex.isEmpty {
            ColorPicker(title, selection: Binding(
                get: { Color(nsColor: NSColor(hex: hex) ?? .labelColor) },
                set: { hex = NSColor($0).hex }
            ), supportsOpacity: false)
        }
    }
}

// MARK: General tab

private struct GeneralTab: View {
    @ObservedObject var model: AppModel
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginProblem: String?
    @State private var asksToReset = false

    var body: some View {
        Form {
            Section("Menu bar") {
                slider("Text size", $model.settings.fontSize, 8...16, unit: "pt")
                slider("Space between pieces", $model.settings.spacing, 0...40, unit: "pt")
            }
            Section("Updates") {
                slider("Check every", $model.settings.refreshMinutes, 1...60, unit: "min")
                slider("Mark as stale after", $model.settings.staleAfterMinutes, 2...120, unit: "min")
                Toggle("Also use live numbers from Claude Code's status line", isOn: $model.settings.useStatusLine)
                TextField("Path to claude", text: $model.settings.claudePath, prompt: Text(detectedPath))
                LabeledContent(model.refreshError ?? "Checks use no tokens.") {
                    Button(model.isRefreshing ? "Checking…" : "Check now", action: model.refresh).disabled(model.isRefreshing)
                }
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
            Button("Reset", role: .destructive) { model.settings = AppSettings() }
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
