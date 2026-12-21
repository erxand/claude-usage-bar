import Foundation

/// The numbers one Claude Code session passed to its status line, as saved by the snippet in the README.
public struct StatusLineReading: Equatable, Sendable {
    public struct Window: Equatable, Sendable {
        public var usedPercent: Double
        public var resetsAt: Date

        public init(usedPercent: Double, resetsAt: Date) {
            self.usedPercent = usedPercent
            self.resetsAt = resetsAt
        }
    }

    public var sessionID: String
    public var recordedAt: Date
    public var windows: [WindowID: Window]

    public init(sessionID: String, recordedAt: Date, windows: [WindowID: Window]) {
        self.sessionID = sessionID
        self.recordedAt = recordedAt
        self.windows = windows
    }

    public init(json: Data) throws {
        let file = try JSONDecoder().decode(File.self, from: json)
        sessionID = file.session_id ?? ""
        recordedAt = Date(timeIntervalSince1970: file.recorded_at)
        windows = [:]
        for (id, limit) in [(WindowID.fiveHour, file.rate_limits.five_hour), (.weekly, file.rate_limits.seven_day)] {
            guard let limit, let used = limit.used_percentage, let resets = limit.resets_at else { continue }
            windows[id] = Window(usedPercent: used, resetsAt: Date(timeIntervalSince1970: resets))
        }
    }

    private struct File: Decodable {
        struct Limit: Decodable {
            var used_percentage: Double?
            var resets_at: Double?
        }
        struct Limits: Decodable {
            var five_hour: Limit?
            var seven_day: Limit?
        }
        var session_id: String?
        var recorded_at: Double
        var rate_limits: Limits
    }
}
