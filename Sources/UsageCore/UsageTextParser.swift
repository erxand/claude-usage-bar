import Foundation

/// Reads the text of Claude Code's `/usage`, for example:
///
///     Current session: 9% used · 1h 56m of 5h · resets Dec 21 at 5:30pm (America/Denver)
///     Current week (all models): 5% used · day 3 of 7 · resets Dec 26 at 1am (America/Denver)
///     Current week (Fable): 0% used · resets Dec 26 at 1am (America/Denver)
///
/// The wording is not a documented format, so each part is read on its own: a reset time that
/// cannot be read costs the countdown, never the percentage.
public enum UsageTextParser {
    public struct NoUsageFound: Error, LocalizedError {
        public let firstLine: String
        public var errorDescription: String? {
            firstLine.isEmpty
                ? "Claude Code returned no usage numbers."
                : "Claude Code returned no usage numbers. It said: \(firstLine)"
        }
    }

    public static func parse(_ text: String, now: Date) throws -> [WindowID: UsageWindow] {
        var windows: [WindowID: UsageWindow] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let line = line.trimmingCharacters(in: .whitespaces)
            guard let id = windowID(line), let used = usedPercent(line) else { continue }
            windows[id] = UsageWindow(usedPercent: used, resetsAt: resetDate(line, now: now), updatedAt: now)
        }
        guard !windows.isEmpty else {
            let first = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
            throw NoUsageFound(firstLine: String(first.prefix(160)))
        }
        return windows
    }

    private static func windowID(_ line: String) -> WindowID? {
        guard let match = line.firstMatch(of: /^Current (session|week)(?: \(([^)]+)\))?\s*:/.ignoresCase()) else {
            return nil
        }
        if match.1.lowercased() == "session" { return .fiveHour }
        guard let scope = match.2, scope.lowercased() != "all models" else { return .weekly }
        return .weeklyModel(String(scope.replacing(/\ only$/.ignoresCase(), with: "")))
    }

    private static func usedPercent(_ line: String) -> Double? {
        guard let match = line.firstMatch(of: /(\d+(?:\.\d+)?)\s*%\s*(used|left|remaining)?/.ignoresCase()),
              let value = Double(match.1) else { return nil }
        let isRemaining = match.2.map { $0.lowercased() != "used" } ?? false
        return isRemaining ? 100 - value : value
    }

    static func resetDate(_ line: String, now: Date) -> Date? {
        guard let start = line.range(of: "resets ", options: .caseInsensitive) else { return nil }
        let text = String(line[start.upperBound...])

        var calendar = Calendar(identifier: .gregorian)
        if let zone = text.firstMatch(of: /\(([^)]+)\)/) {
            // A wrong time zone would give a confidently wrong countdown, so no zone means no countdown.
            guard let timeZone = TimeZone(identifier: String(zone.1)) else { return nil }
            calendar.timeZone = timeZone
        }

        guard let time = text.firstMatch(of: /\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b/.ignoresCase()),
              let hour12 = Int(time.1), (1...12).contains(hour12) else { return nil }
        let hour = hour12 % 12 + (time.3.lowercased() == "pm" ? 12 : 0)
        let minute = time.2.flatMap { Int($0) } ?? 0

        guard let date = text.firstMatch(
            of: /\b(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\.? (\d{1,2})(?:, (\d{4}))?/.ignoresCase()
        ) else {
            // Only a time: the next time the clock shows it.
            return calendar.nextDate(
                after: now, matching: DateComponents(hour: hour, minute: minute, second: 0), matchingPolicy: .nextTime
            )
        }

        let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        guard let month = months.firstIndex(of: date.1.lowercased()), let day = Int(date.2) else { return nil }
        let year = date.3.flatMap { Int($0) }
        var parts = DateComponents(
            year: year ?? calendar.component(.year, from: now), month: month + 1, day: day, hour: hour, minute: minute
        )
        guard let reset = calendar.date(from: parts) else { return nil }
        if year == nil, reset < now.addingTimeInterval(-86400) {
            // No year in the text and long past: it is a January date seen in December.
            parts.year! += 1
            return calendar.date(from: parts)
        }
        return reset
    }
}
