import Foundation

/// The things a limit can show in the menu bar. Each limit has one of each, on or off.
public enum WidgetKind: String, Codable, CaseIterable, Sendable {
    case label, percent, bar, ring, timeLeft, timeBar, timeRing, resetTime, pace

    public var title: String {
        switch self {
        case .label: "Label"
        case .percent: "Percent"
        case .bar: "Usage bar"
        case .ring: "Usage ring"
        case .timeLeft: "Time left"
        case .timeBar: "Time bar"
        case .timeRing: "Time ring"
        case .resetTime: "Reset time"
        case .pace: "Pace"
        }
    }

    public var help: String {
        switch self {
        case .label: "The name of the limit"
        case .percent: "How much of the limit you have used, or have left"
        case .bar: "Usage as a bar"
        case .ring: "Usage as a ring"
        case .timeLeft: "How long until the limit resets"
        case .timeBar: "Time left as a bar that empties"
        case .timeRing: "Time left as a ring that empties"
        case .resetTime: "The clock time of the reset"
        case .pace: "Your usage compared with an even spend. Above 1.0× you run out before the reset"
        }
    }

    public var isBar: Bool { self == .bar || self == .timeBar }
    public var isRing: Bool { self == .ring || self == .timeRing }
    public var showsUsage: Bool { self == .percent || self == .bar || self == .ring }
}

public enum UsageDirection: String, Codable, CaseIterable, Sendable {
    case used, left
}

public enum TimeFormat: String, Codable, CaseIterable, Sendable {
    case short, colon, largest, percent

    public var example: String {
        switch self {
        case .short: "3h 4m"
        case .colon: "3:04"
        case .largest: "3h"
        case .percent: "61%"
        }
    }
}

public enum PaceFormat: String, Codable, CaseIterable, Sendable {
    case ratio, difference

    public var example: String {
        switch self {
        case .ratio: "1.3×"
        case .difference: "+30%"
        }
    }
}

public struct BarWidget: Codable, Equatable, Identifiable, Sendable {
    /// Turns to the warning and critical colors as usage rises.
    public static let automaticColor = "auto"
    /// The menu bar's own text color.
    public static let plainColor = "plain"

    public var kind: WidgetKind
    public var on = false
    /// The limit's label in small text above the widget.
    public var labelAbove = false
    /// "auto", "plain" or "#RRGGBB".
    public var color = BarWidget.automaticColor
    public var direction = UsageDirection.used
    public var timeFormat = TimeFormat.short
    public var paceFormat = PaceFormat.ratio
    /// The length of a bar.
    public var width: Double = 40

    public var id: WidgetKind { kind }

    public init(_ kind: WidgetKind, on: Bool = false) {
        self.kind = kind
        self.on = on
    }

    enum CodingKeys: String, CodingKey {
        case kind, on, labelAbove, color, direction, timeFormat, paceFormat, width
    }

    /// Only `kind` is required. A widget that someone took the trouble to write down is on.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try c.decode(WidgetKind.self, forKey: .kind))
        on = try c.decodeIfPresent(Bool.self, forKey: .on) ?? true
        labelAbove = try c.decodeIfPresent(Bool.self, forKey: .labelAbove) ?? labelAbove
        color = try c.decodeIfPresent(String.self, forKey: .color) ?? color
        direction = try c.decodeIfPresent(UsageDirection.self, forKey: .direction) ?? direction
        timeFormat = try c.decodeIfPresent(TimeFormat.self, forKey: .timeFormat) ?? timeFormat
        paceFormat = try c.decodeIfPresent(PaceFormat.self, forKey: .paceFormat) ?? paceFormat
        width = min(max(try c.decodeIfPresent(Double.self, forKey: .width) ?? width, 10), 200)
    }
}

/// One limit (5-hour, weekly, or a model's weekly limit) and what it shows in the menu bar.
public struct LimitSettings: Codable, Equatable, Identifiable, Sendable {
    public var window: WindowID
    public var on = true
    public var label: String
    public var warnAt: Double = 75
    public var criticalAt: Double = 90
    /// Every kind exactly once. The ones that are on come first, in menu bar order.
    public private(set) var widgets: [BarWidget]

    public var id: WindowID { window }
    public var activeWidgets: [BarWidget] { widgets.filter(\.on) }
    public var inactiveWidgets: [BarWidget] { widgets.filter { !$0.on } }

    public init(window: WindowID, on: Bool = true, widgets: [BarWidget] = [BarWidget(.label, on: true), BarWidget(.percent, on: true), BarWidget(.timeLeft, on: true)]) {
        self.window = window
        self.on = on
        label = window == .fiveHour ? "5h" : window == .weekly ? "wk" : window.modelName ?? window.rawValue
        self.widgets = Self.complete(widgets)
    }

    enum CodingKeys: String, CodingKey {
        case window, on, label, warnAt, criticalAt, widgets
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(window: try c.decode(WindowID.self, forKey: .window))
        on = try c.decodeIfPresent(Bool.self, forKey: .on) ?? on
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? label
        warnAt = try c.decodeIfPresent(Double.self, forKey: .warnAt) ?? warnAt
        criticalAt = try c.decodeIfPresent(Double.self, forKey: .criticalAt) ?? criticalAt
        widgets = Self.complete(try c.decodeIfPresent([BarWidget].self, forKey: .widgets) ?? widgets)
    }

    /// Turns a widget on, as the last one in the menu bar, or off.
    public mutating func toggle(_ kind: WidgetKind) {
        guard let index = widgets.firstIndex(where: { $0.kind == kind }) else { return }
        var widget = widgets.remove(at: index)
        widget.on.toggle()
        widgets.insert(widget, at: activeWidgets.count)
    }

    /// Moves a widget that is on to a place among the ones that are on.
    public mutating func move(_ kind: WidgetKind, to place: Int) {
        guard let index = widgets.firstIndex(where: { $0.kind == kind }), widgets[index].on else { return }
        let widget = widgets.remove(at: index)
        widgets.insert(widget, at: min(max(place, 0), activeWidgets.count))
    }

    /// Changes one widget's options. Turning it on or off is `toggle`'s job, because that also moves it.
    public mutating func replaceOptions(with widget: BarWidget) {
        guard let index = widgets.firstIndex(where: { $0.kind == widget.kind }) else { return }
        let wasOn = widgets[index].on
        widgets[index] = widget
        widgets[index].on = wasOn
    }

    private static func complete(_ widgets: [BarWidget]) -> [BarWidget] {
        var seen = Set<WidgetKind>()
        var result = widgets.filter { seen.insert($0.kind).inserted }
        result += WidgetKind.allCases.filter { !seen.contains($0) }.map { BarWidget($0) }
        return result.filter(\.on) + result.filter { !$0.on }
    }
}

public struct AppSettings: Codable, Sendable {
    /// In menu bar order.
    public var limits: [LimitSettings] = AppSettings.defaultLimits
    public var lineBetweenLimits = true
    public var fontSize: Double = 12
    public var boldText = false
    public var spacing: Double = 6
    public var warnColor = "#FF9F0A"
    public var criticalColor = "#FF453A"

    public var refreshMinutes: Double = 5
    public var staleAfterMinutes: Double = 20
    public var useStatusLine = true
    /// Empty means look in the usual places.
    public var claudePath = ""

    public init() {}

    public static var defaultLimits: [LimitSettings] {
        var weekLeft = BarWidget(.timeLeft, on: true)
        weekLeft.timeFormat = .largest
        return [
            LimitSettings(window: .fiveHour),
            LimitSettings(window: .weekly, widgets: [BarWidget(.label, on: true), BarWidget(.percent, on: true), weekLeft]),
        ]
    }

    /// Adds limits that Claude Code reported and the settings don't have yet, turned off.
    /// Returns whether there were any.
    public mutating func addMissingLimits(_ reported: some Sequence<WindowID>) -> Bool {
        let missing = Set(reported).subtracting(limits.map(\.window)).sorted(by: WindowID.displayOrder)
        limits += missing.map { LimitSettings(window: $0, on: false) }
        return !missing.isEmpty
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        limits = try c.decodeIfPresent([LimitSettings].self, forKey: .limits) ?? limits
        lineBetweenLimits = try c.decodeIfPresent(Bool.self, forKey: .lineBetweenLimits) ?? lineBetweenLimits
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? fontSize
        boldText = try c.decodeIfPresent(Bool.self, forKey: .boldText) ?? boldText
        spacing = try c.decodeIfPresent(Double.self, forKey: .spacing) ?? spacing
        warnColor = try c.decodeIfPresent(String.self, forKey: .warnColor) ?? warnColor
        criticalColor = try c.decodeIfPresent(String.self, forKey: .criticalColor) ?? criticalColor
        refreshMinutes = try c.decodeIfPresent(Double.self, forKey: .refreshMinutes) ?? refreshMinutes
        staleAfterMinutes = try c.decodeIfPresent(Double.self, forKey: .staleAfterMinutes) ?? staleAfterMinutes
        useStatusLine = try c.decodeIfPresent(Bool.self, forKey: .useStatusLine) ?? useStatusLine
        claudePath = try c.decodeIfPresent(String.self, forKey: .claudePath) ?? claudePath
        // The file can be edited by hand, so keep the numbers inside what the app can draw and poll,
        // and keep each limit once: the settings window finds a limit by its name.
        refreshMinutes = min(max(refreshMinutes, 1), 120)
        staleAfterMinutes = min(max(staleAfterMinutes, 2), 1440)
        fontSize = min(max(fontSize, 8), 16)
        spacing = min(max(spacing, 0), 40)
        var seen = Set<WindowID>()
        limits = limits.filter { seen.insert($0.window).inserted }
    }

    public static func decode(_ data: Data) throws -> AppSettings {
        do {
            return try JSONDecoder().decode(AppSettings.self, from: data)
        } catch let error as DecodingError {
            throw Unreadable(error)
        }
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self) + Data("\n".utf8)
    }

    /// Says where a hand-edited file went wrong.
    public struct Unreadable: Error, LocalizedError {
        public let errorDescription: String?

        init(_ error: DecodingError) {
            let context: DecodingError.Context
            switch error {
            case .typeMismatch(_, let c), .valueNotFound(_, let c), .keyNotFound(_, let c), .dataCorrupted(let c):
                context = c
            @unknown default:
                errorDescription = error.localizedDescription
                return
            }
            let path = context.codingPath.map { $0.intValue.map { "[\($0)]" } ?? ".\($0.stringValue)" }.joined()
            let place = path.isEmpty ? "" : " at \(path.drop { $0 == "." })"
            errorDescription = "settings.json has a problem\(place): \(context.debugDescription)"
        }
    }
}
