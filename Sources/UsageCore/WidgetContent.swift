import Foundation

/// What a widget says right now, before any drawing.
public struct WidgetContent: Equatable, Sendable {
    public var text: String
    /// 0 to 1, for bars and rings. Nil when the number is not known.
    public var fraction: Double?
    /// Where the widget is on the scale of its color ranges. Nil when the number is not known.
    public var colorValue: Double?

    public static let unknownText = "–"

    public init(
        widget: BarWidget, limit: LimitSettings, window: UsageWindow?, now: Date,
        locale: Locale = .current, timeZone: TimeZone = .current
    ) {
        text = Self.unknownText
        fraction = nil
        colorValue = nil

        if widget.kind == .label { text = limit.label }
        guard let window, !window.isExpired(at: now) else { return }
        let duration = limit.window.duration
        let pace = window.pace(at: now, duration: duration)

        switch widget.kind {
        case .label:
            return
        case .percent, .bar, .ring:
            let shown = widget.direction == .used ? window.usedPercent : max(100 - window.usedPercent, 0)
            text = "\(Int(shown.rounded()))%"
            fraction = min(max(shown / 100, 0), 1)
        case .timeLeft, .timeBar, .timeRing:
            if let left = window.timeLeft(at: now) {
                fraction = min(left / duration, 1)
                text = Self.timeLeft(left, duration: duration, format: widget.timeFormat)
            }
        case .resetTime:
            if let reset = window.resetsAt {
                text = Self.clock(reset, now: now, locale: locale, timeZone: timeZone)
            }
        case .pace:
            guard let pace else { return }
            text = Self.pace(pace, format: widget.paceFormat)
            colorValue = (pace * 100).rounded()
            return
        }
        // Rounded like the text, so that a widget that says 75% has the color for 75%.
        colorValue = window.usedPercent.rounded()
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
