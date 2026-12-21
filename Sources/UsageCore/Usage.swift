import Foundation

/// Which limit a number belongs to: "fiveHour", "weekly", or "weekly:<model>".
/// A plain string, so a model limit that does not exist yet needs no code change.
public struct WindowID: RawRepresentable, Hashable, Codable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let fiveHour = WindowID(rawValue: "fiveHour")
    public static let weekly = WindowID(rawValue: "weekly")
    public static func weeklyModel(_ name: String) -> WindowID { WindowID(rawValue: "weekly:\(name)") }

    public var modelName: String? {
        rawValue.hasPrefix("weekly:") ? String(rawValue.dropFirst("weekly:".count)) : nil
    }

    public var title: String {
        if self == .fiveHour { return "5-hour" }
        if self == .weekly { return "Weekly" }
        return modelName.map { "\($0) weekly" } ?? rawValue
    }

    public var duration: TimeInterval {
        self == .fiveHour ? 5 * 3600 : 7 * 86400
    }

    /// 5-hour first, then weekly, then the model limits by name.
    public static func displayOrder(_ a: WindowID, _ b: WindowID) -> Bool {
        func rank(_ id: WindowID) -> Int { id == .fiveHour ? 0 : id == .weekly ? 1 : 2 }
        return (rank(a), a.rawValue) < (rank(b), b.rawValue)
    }
}

public struct UsageWindow: Equatable, Sendable {
    public var usedPercent: Double
    public var resetsAt: Date?
    public var updatedAt: Date

    public init(usedPercent: Double, resetsAt: Date?, updatedAt: Date) {
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
        self.updatedAt = updatedAt
    }

    /// Once the reset time passes, the old percentage says nothing about the new window.
    public func isExpired(at now: Date) -> Bool {
        resetsAt.map { $0 <= now } ?? false
    }

    public func timeLeft(at now: Date) -> TimeInterval? {
        guard let resetsAt, resetsAt > now else { return nil }
        return resetsAt.timeIntervalSince(now)
    }

    /// Usage compared with an even spend over the window: 1.0 lands exactly on the limit at reset.
    /// Nil in the first 2% of a window, when any usage at all looks like a wild pace.
    public func pace(at now: Date, duration: TimeInterval) -> Double? {
        guard let left = timeLeft(at: now) else { return nil }
        let elapsed = 1 - min(left / duration, 1)
        guard elapsed >= 0.02 else { return nil }
        return usedPercent / 100 / elapsed
    }
}

/// Combines the two sources of usage numbers.
///
/// - The poll (`claude -p "/usage"`) is complete, so it replaces everything.
/// - The status line only knows what its own session last heard, and idle sessions repeat old
///   numbers. Within one window usage only goes up, so the higher number is the newer one.
public struct UsageTracker: Sendable {
    public private(set) var windows: [WindowID: UsageWindow] = [:]
    private var lastReadingBySession: [String: [WindowID: StatusLineReading.Window]] = [:]

    /// The poll rounds reset times to the minute; the status line does not.
    private static let sameWindowTolerance: TimeInterval = 90

    public init() {}

    public mutating func apply(poll: [WindowID: UsageWindow]) {
        var merged = poll
        for (id, window) in poll {
            if let exact = windows[id]?.resetsAt, let rounded = window.resetsAt, Self.isSameWindow(exact, rounded) {
                merged[id]?.resetsAt = exact
            }
        }
        windows = merged
    }

    public mutating func apply(statusLine reading: StatusLineReading) {
        let previous = lastReadingBySession[reading.sessionID] ?? [:]
        lastReadingBySession[reading.sessionID] = reading.windows

        for (id, new) in reading.windows where previous[id] != new {
            if let current = windows[id], let currentReset = current.resetsAt {
                if Self.isSameWindow(currentReset, new.resetsAt) {
                    windows[id] = UsageWindow(
                        usedPercent: max(current.usedPercent, new.usedPercent),
                        resetsAt: new.resetsAt,
                        updatedAt: max(current.updatedAt, reading.recordedAt)
                    )
                    continue
                }
                if new.resetsAt < currentReset { continue }
            }
            windows[id] = UsageWindow(
                usedPercent: new.usedPercent, resetsAt: new.resetsAt, updatedAt: reading.recordedAt
            )
        }
    }

    private static func isSameWindow(_ a: Date, _ b: Date) -> Bool {
        abs(a.timeIntervalSince(b)) <= sameWindowTolerance
    }
}
