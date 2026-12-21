import Foundation

/// What a piece says right now, before any drawing.
public struct PieceContent: Equatable, Sendable {
    public enum Level: Sendable { case normal, warning, critical }

    public var text: String
    /// 0 to 1, for bars and rings. Nil when the number is not known.
    public var fraction: Double?
    public var level: Level

    public static let unknownText = "–"

    public init(piece: Piece, windows: [WindowID: UsageWindow], now: Date, locale: Locale = .current, timeZone: TimeZone = .current) {
        text = Self.unknownText
        fraction = nil
        level = .normal

        if piece.kind == .divider {
            text = piece.label
            return
        }
        guard let window = windows[piece.window], !window.isExpired(at: now) else { return }
        let duration = piece.window.duration
        let pace = window.pace(at: now, duration: duration)

        switch piece.kind {
        case .usage:
            let shown = piece.direction == .used ? window.usedPercent : max(100 - window.usedPercent, 0)
            text = "\(Int(shown.rounded()))%"
            fraction = min(max(shown / 100, 0), 1)
        case .timeLeft:
            if let left = window.timeLeft(at: now) {
                fraction = min(left / duration, 1)
                text = Self.timeLeft(left, duration: duration, format: piece.timeFormat)
            }
        case .resetTime:
            if let reset = window.resetsAt {
                text = Self.clock(reset, now: now, locale: locale, timeZone: timeZone)
            }
        case .pace:
            if let pace { text = Self.pace(pace, format: piece.paceFormat) }
        case .divider:
            break
        }

        let measure = piece.kind == .pace ? (pace ?? 0) * 100 : window.usedPercent
        if measure >= piece.criticalAt {
            level = .critical
        } else if measure >= piece.warnAt {
            level = .warning
        }
    }

    public static func timeLeft(_ seconds: TimeInterval, duration: TimeInterval, format: TimeFormat) -> String {
        let minutes = Int(seconds / 60)
        let (d, h, m) = (minutes / 1440, minutes / 60 % 24, minutes % 60)
        switch format {
        case .short:
            if d > 0 { return "\(d)d \(h)h" }
            if h > 0 { return "\(h)h \(m)m" }
            return m > 0 ? "\(m)m" : "<1m"
        case .colon:
            let clock = String(format: "%d:%02d", h, m)
            return d > 0 ? "\(d)d \(clock)" : clock
        case .largest:
            if d > 0 { return "\(d)d" }
            if h > 0 { return "\(h)h" }
            return m > 0 ? "\(m)m" : "<1m"
        case .percent:
            return "\(Int((min(seconds / duration, 1) * 100).rounded()))%"
        }
    }

    static func pace(_ pace: Double, format: PaceFormat) -> String {
        switch format {
        case .ratio:
            return String(format: "%.1f×", pace)
        case .difference:
            let percent = Int(((pace - 1) * 100).rounded())
            return percent > 0 ? "+\(percent)%" : "\(percent)%"
        }
    }

    /// The time today, or the day and time after today.
    public static func clock(_ date: Date, now: Date, locale: Locale, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate(calendar.isDate(date, inSameDayAs: now) ? "jmm" : "EEEjmm")
        return formatter.string(from: date)
    }
}
