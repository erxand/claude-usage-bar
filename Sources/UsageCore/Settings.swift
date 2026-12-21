import Foundation

public enum PieceKind: String, Codable, CaseIterable, Sendable {
    case usage, timeLeft, resetTime, pace, divider

    public var title: String {
        switch self {
        case .usage: "Usage"
        case .timeLeft: "Time left"
        case .resetTime: "Reset time"
        case .pace: "Pace"
        case .divider: "Divider"
        }
    }

    public var hasFraction: Bool { self == .usage || self == .timeLeft }
}

public enum PieceStyle: String, Codable, CaseIterable, Sendable {
    case text, bar, ring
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
        case .percent: "61% of the window"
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

public enum LabelPosition: String, Codable, CaseIterable, Sendable {
    case left, top
}

/// One thing in the menu bar. Colors are "#RRGGBB"; an empty color means the menu bar's own text color.
public struct Piece: Codable, Identifiable, Sendable {
    /// Only for the settings window's list; not saved.
    public var id = UUID()

    public var kind: PieceKind
    public var window: WindowID = .fiveHour
    public var style: PieceStyle = .text
    public var direction: UsageDirection = .used
    public var timeFormat: TimeFormat = .short
    public var paceFormat: PaceFormat = .ratio
    public var label = ""
    public var labelPosition: LabelPosition = .left
    /// Text: the least space to take, 0 for only what it needs. Bar: its length.
    public var width: Double = 0
    public var bold = false
    public var color = ""
    public var colorByLevel = true
    public var warnAt: Double = 75
    public var criticalAt: Double = 90
    public var warnColor = "#FF9F0A"
    public var criticalColor = "#FF453A"

    public init(kind: PieceKind) {
        self.kind = kind
        if kind == .pace {
            warnAt = 110
            criticalAt = 150
        }
    }

    enum CodingKeys: String, CodingKey {
        case kind, window, style, direction, timeFormat, paceFormat, label, labelPosition, width, bold
        case color, colorByLevel, warnAt, criticalAt, warnColor, criticalColor
    }

    /// Only `kind` is required, so a hand-written piece can be as short as {"kind": "pace"}.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(kind: try c.decode(PieceKind.self, forKey: .kind))
        window = try c.decodeIfPresent(WindowID.self, forKey: .window) ?? window
        style = try c.decodeIfPresent(PieceStyle.self, forKey: .style) ?? style
        direction = try c.decodeIfPresent(UsageDirection.self, forKey: .direction) ?? direction
        timeFormat = try c.decodeIfPresent(TimeFormat.self, forKey: .timeFormat) ?? timeFormat
        paceFormat = try c.decodeIfPresent(PaceFormat.self, forKey: .paceFormat) ?? paceFormat
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? label
        labelPosition = try c.decodeIfPresent(LabelPosition.self, forKey: .labelPosition) ?? labelPosition
        width = try c.decodeIfPresent(Double.self, forKey: .width) ?? width
        bold = try c.decodeIfPresent(Bool.self, forKey: .bold) ?? bold
        color = try c.decodeIfPresent(String.self, forKey: .color) ?? color
        colorByLevel = try c.decodeIfPresent(Bool.self, forKey: .colorByLevel) ?? colorByLevel
        warnAt = try c.decodeIfPresent(Double.self, forKey: .warnAt) ?? warnAt
        criticalAt = try c.decodeIfPresent(Double.self, forKey: .criticalAt) ?? criticalAt
        warnColor = try c.decodeIfPresent(String.self, forKey: .warnColor) ?? warnColor
        criticalColor = try c.decodeIfPresent(String.self, forKey: .criticalColor) ?? criticalColor
    }

    public var title: String {
        switch kind {
        case .divider: label.isEmpty ? "Divider" : "Divider \"\(label)\""
        case .usage: "\(window.title) \(direction == .used ? "used" : "unused")"
        case .timeLeft, .resetTime, .pace: "\(window.title) \(kind.title.lowercased())"
        }
    }
}

public struct AppSettings: Codable, Sendable {
    public var refreshMinutes: Double = 5
    public var staleAfterMinutes: Double = 20
    public var useStatusLine = true
    /// Empty means look in the usual places.
    public var claudePath = ""
    public var fontSize: Double = 12
    public var spacing: Double = 6
    public var pieces: [Piece] = AppSettings.defaultPieces

    public init() {}

    public static var defaultPieces: [Piece] {
        var session = Piece(kind: .usage)
        session.label = "5h"
        let sessionLeft = Piece(kind: .timeLeft)
        var week = Piece(kind: .usage)
        week.window = .weekly
        week.label = "wk"
        var weekLeft = Piece(kind: .timeLeft)
        weekLeft.window = .weekly
        weekLeft.timeFormat = .largest
        return [session, sessionLeft, Piece(kind: .divider), week, weekLeft]
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        refreshMinutes = try c.decodeIfPresent(Double.self, forKey: .refreshMinutes) ?? refreshMinutes
        staleAfterMinutes = try c.decodeIfPresent(Double.self, forKey: .staleAfterMinutes) ?? staleAfterMinutes
        useStatusLine = try c.decodeIfPresent(Bool.self, forKey: .useStatusLine) ?? useStatusLine
        claudePath = try c.decodeIfPresent(String.self, forKey: .claudePath) ?? claudePath
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? fontSize
        spacing = try c.decodeIfPresent(Double.self, forKey: .spacing) ?? spacing
        pieces = try c.decodeIfPresent([Piece].self, forKey: .pieces) ?? pieces
        // The file can be edited by hand, so keep the numbers inside what the app can draw and poll.
        refreshMinutes = min(max(refreshMinutes, 1), 120)
        staleAfterMinutes = min(max(staleAfterMinutes, 2), 1440)
        fontSize = min(max(fontSize, 8), 16)
        spacing = min(max(spacing, 0), 40)
        for index in pieces.indices { pieces[index].width = min(max(pieces[index].width, 0), 300) }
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
