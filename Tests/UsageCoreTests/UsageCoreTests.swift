import Foundation
import Testing
@testable import UsageCore

private func date(_ iso: String) -> Date {
    ISO8601DateFormatter().date(from: iso)!
}

private let now = date("2026-12-21T21:26:00Z") // 2:26pm in Denver

@Suite struct ParserTests {
    static let sample = """
    You are currently using your subscription to power your Claude Code usage

    Current session: 9% used · 1h 56m of 5h · resets Dec 21 at 5:30pm (America/Denver)
    Current week (all models): 5% used · day 3 of 7 · resets Dec 26 at 1am (America/Denver)
    Current week (Fable): 0% used · resets Dec 26 at 1am (America/Denver)

    What's contributing to your usage?
      57%  Start fresh when you switch tasks · run /clear
      Top skills: /rex 8%
    """

    @Test func readsEveryLimit() throws {
        let windows = try UsageTextParser.parse(Self.sample, now: now)
        #expect(windows.count == 3)
        #expect(windows[.fiveHour]?.usedPercent == 9)
        #expect(windows[.fiveHour]?.resetsAt == date("2026-12-22T00:30:00Z"))
        #expect(windows[.weekly]?.usedPercent == 5)
        #expect(windows[.weekly]?.resetsAt == date("2026-12-26T08:00:00Z"))
        #expect(windows[.weeklyModel("Fable")]?.usedPercent == 0)
    }

    @Test func keepsThePercentageWhenTheResetTimeIsUnreadable() throws {
        let windows = try UsageTextParser.parse("Current session: 42% used · resets in a while", now: now)
        #expect(windows[.fiveHour]?.usedPercent == 42)
        #expect(windows[.fiveHour]?.resetsAt == nil)
    }

    @Test func keepsThePercentageWhenThereIsNoResetTime() throws {
        #expect(try UsageTextParser.parse("Current session: 0% used", now: now)[.fiveHour]?.usedPercent == 0)
    }

    @Test func turnsRemainingIntoUsed() throws {
        #expect(try UsageTextParser.parse("Current session: 30% left", now: now)[.fiveHour]?.usedPercent == 70)
    }

    @Test func aTimeWithoutADateIsTheNextOne() {
        #expect(UsageTextParser.resetDate("resets 5:30pm (America/Denver)", now: now) == date("2026-12-22T00:30:00Z"))
        #expect(UsageTextParser.resetDate("resets 1am (America/Denver)", now: now) == date("2026-12-22T08:00:00Z"))
    }

    @Test func januarySeenInDecemberIsNextYear() {
        #expect(UsageTextParser.resetDate("resets Jan 2 at 12am (UTC)", now: now) == date("2027-01-02T00:00:00Z"))
    }

    @Test func anUnknownTimeZoneGivesNoCountdown() {
        #expect(UsageTextParser.resetDate("resets Dec 26 at 1am (Mars/Olympus)", now: now) == nil)
    }

    @Test func textWithoutUsageIsAnErrorThatQuotesIt() {
        let error = #expect(throws: UsageTextParser.NoUsageFound.self) {
            try UsageTextParser.parse("Please run /login", now: now)
        }
        #expect(error?.localizedDescription.contains("Please run /login") == true)
    }
}

@Suite struct TrackerTests {
    let reset = date("2026-12-22T00:30:00Z")

    func reading(_ session: String, _ percent: Double, resets: Date? = nil, at time: Date = now) -> StatusLineReading {
        StatusLineReading(
            sessionID: session, recordedAt: time,
            windows: [.fiveHour: .init(usedPercent: percent, resetsAt: resets ?? reset)]
        )
    }

    func polled(_ percent: Double, resets: Date? = nil) -> [WindowID: UsageWindow] {
        [.fiveHour: UsageWindow(usedPercent: percent, resetsAt: resets ?? reset, updatedAt: now)]
    }

    @Test func aHigherStatusLineNumberWins() {
        var tracker = UsageTracker()
        tracker.apply(poll: polled(9))
        tracker.apply(statusLine: reading("a", 12))
        #expect(tracker.windows[.fiveHour]?.usedPercent == 12)
    }

    @Test func anIdleSessionCannotLowerTheNumber() {
        var tracker = UsageTracker()
        tracker.apply(poll: polled(40))
        tracker.apply(statusLine: reading("idle", 12))
        #expect(tracker.windows[.fiveHour]?.usedPercent == 40)
    }

    @Test func aRepeatedReadingDoesNotUndoAPollThatWentDown() {
        var tracker = UsageTracker()
        tracker.apply(statusLine: reading("idle", 40))
        tracker.apply(poll: polled(0))
        tracker.apply(statusLine: reading("idle", 40, at: now.addingTimeInterval(60)))
        #expect(tracker.windows[.fiveHour]?.usedPercent == 0)
    }

    @Test func aNewWindowReplacesTheOldOneAndAnOldOneIsIgnored() {
        var tracker = UsageTracker()
        tracker.apply(poll: polled(95))
        let next = reset.addingTimeInterval(5 * 3600)
        tracker.apply(statusLine: reading("a", 1, resets: next))
        #expect(tracker.windows[.fiveHour]?.usedPercent == 1)
        tracker.apply(statusLine: reading("b", 95))
        #expect(tracker.windows[.fiveHour]?.usedPercent == 1)
    }

    @Test func aPollKeepsTheExactResetTimeAndDropsMissingWindows() {
        var tracker = UsageTracker()
        let exact = reset.addingTimeInterval(-20)
        tracker.apply(statusLine: StatusLineReading(sessionID: "a", recordedAt: now, windows: [
            .fiveHour: .init(usedPercent: 5, resetsAt: exact), .weekly: .init(usedPercent: 5, resetsAt: exact),
        ]))
        tracker.apply(poll: polled(9))
        #expect(tracker.windows[.fiveHour]?.resetsAt == exact)
        #expect(tracker.windows[.weekly] == nil)
    }

    @Test func readsTheStatusLineFile() throws {
        let json = #"{"session_id":"s","recorded_at":1797888326.5,"rate_limits":{"five_hour":{"used_percentage":9,"resets_at":1797899400},"seven_day":null}}"#
        let reading = try StatusLineReading(json: Data(json.utf8))
        #expect(reading.windows == [.fiveHour: .init(usedPercent: 9, resetsAt: Date(timeIntervalSince1970: 1_797_899_400))])
    }
}

@Suite struct ContentTests {
    let session = UsageWindow(usedPercent: 80, resetsAt: now.addingTimeInterval(2.5 * 3600), updatedAt: now)
    let week = UsageWindow(usedPercent: 5, resetsAt: now.addingTimeInterval(4 * 86400 + 11 * 3600), updatedAt: now)

    func content(
        _ kind: WidgetKind, _ id: WindowID = .fiveHour, at time: Date = now,
        _ change: (inout BarWidget) -> Void = { _ in }
    ) -> WidgetContent {
        var widget = BarWidget(kind, on: true)
        change(&widget)
        return WidgetContent(
            widget: widget, limit: LimitSettings(window: id), window: id == .fiveHour ? session : id == .weekly ? week : nil, now: time,
            locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "America/Denver")!
        )
    }

    @Test func usage() {
        #expect(content(.percent).text == "80%")
        #expect(content(.percent).colorValue == 80)
        #expect(content(.percent) { $0.direction = .left }.text == "20%")
        #expect(content(.percent) { $0.direction = .left }.colorValue == 80)
        #expect(content(.ring).fraction == 0.8)
    }

    @Test func timeLeftInBothWindows() {
        #expect(content(.timeLeft).text == "2h 30m")
        #expect(content(.timeBar).fraction == 0.5)
        #expect(content(.timeLeft) { $0.timeFormat = .colon }.text == "2:30")
        #expect(content(.timeLeft) { $0.timeFormat = .percent }.text == "50%")
        #expect(content(.timeLeft, .weekly).text == "4d 11h")
        #expect(content(.timeLeft, .weekly) { $0.timeFormat = .colon }.text == "4d 11:00")
        #expect(content(.timeLeft, .weekly) { $0.timeFormat = .largest }.text == "4d")
        #expect(WidgetContent.timeLeft(30, duration: 18000, format: .short) == "<1m")
    }

    @Test func pace() {
        #expect(content(.pace).text == "1.6×")
        #expect(content(.pace).colorValue == 160)
        #expect(content(.pace) { $0.paceFormat = .difference }.text == "+60%")
        let early = now.addingTimeInterval(-2.5 * 3600 + 60)
        #expect(content(.pace, at: early).text == WidgetContent.unknownText)
    }

    @Test func resetTime() {
        // DateFormatter puts a narrow no-break space before AM and PM.
        #expect(content(.resetTime).text.replacing("\u{202F}", with: " ") == "4:56 PM")
        #expect(content(.resetTime, .weekly).text.hasPrefix("Sat"))
    }

    @Test func anExpiredOrMissingWindowIsUnknownNotOld() {
        let later = now.addingTimeInterval(3 * 3600)
        #expect(content(.percent, at: later).text == WidgetContent.unknownText)
        #expect(content(.percent, at: later) == content(.percent, .weeklyModel("None")))
        #expect(content(.label, at: later).text == "5h")
    }
}

@Suite struct ColorRangesTests {
    typealias Range = ColorRanges.Range

    func starts(_ ranges: ColorRanges) -> [Double] { ranges.ranges.map(\.from) }

    @Test func picksTheColorAtTheBoundaries() {
        let ranges = ColorRanges([Range(from: 0, color: "white"), Range(from: 75, color: "yellow"), Range(from: 90, color: "red")])
        #expect([0, 74, 75, 89, 90, 100, 130].map(ranges.color) == ["white", "white", "yellow", "yellow", "red", "red", "red"])
    }

    @Test func putsAnyListInOrder() {
        #expect(starts(ColorRanges([Range(from: 90, color: "c"), Range(from: 20, color: "b"), Range(from: 90, color: "d")])) == [0, 90])
        #expect(ColorRanges([]).color(at: 50) == "plain")
    }

    @Test func aStartStopsAtItsNeighbors() {
        var ranges = ColorRanges.usage
        ranges.setStart(95, at: 1, scale: 100)
        #expect(starts(ranges) == [0, 89, 90])
        ranges.setStart(0, at: 1, scale: 100)
        #expect(starts(ranges) == [0, 1, 90])
        ranges.setStart(500, at: 2, scale: 100)
        ranges.setStart(50, at: 0, scale: 100)
        #expect(starts(ranges) == [0, 1, 100])
    }

    @Test func splitAndRemove() {
        var ranges = ColorRanges.usage
        ranges.split(2, scale: 100)
        #expect(starts(ranges) == [0, 75, 90, 95])
        #expect(ranges.ranges[3].color == ranges.ranges[2].color)
        ranges.remove(0)
        #expect(starts(ranges) == [0, 90, 95])
        ranges.remove(2)
        ranges.remove(1)
        ranges.remove(0)
        #expect(starts(ranges) == [0])
        var narrow = ColorRanges([Range(from: 0, color: "a"), Range(from: 99, color: "b")])
        narrow.split(1, scale: 100)
        #expect(starts(narrow) == [0, 99])
    }

    @Test func applyToAllSkipsLabelsAndPace() {
        var settings = AppSettings()
        let ranges = ColorRanges([Range(from: 0, color: "#FFFFFF"), Range(from: 50, color: "#FF0000")])
        settings.useColorRangesEverywhere(ranges)
        for widget in settings.limits.flatMap(\.widgets) {
            #expect((widget.colorRanges == ranges) == widget.kind.followsUsage)
        }
        #expect(settings.limits[1].usageColor(at: 49.6) == "#FF0000")
    }

    @Test func readsAPlainListAndOldFiles() throws {
        let settings = try AppSettings.decode(Data(#"""
        {"warnColor": "#FF9F0A", "limits": [{"window": "weekly", "warnAt": 75, "widgets": [
          {"kind": "ring", "colorRanges": [{"from": 0, "color": "#FFFFFF"}, {"from": 60, "color": "#FFD60A"}]}, {"kind": "bar"}
        ]}]}
        """#.utf8))
        #expect(starts(settings.limits[0].widgets[0].colorRanges) == [0, 60])
        #expect(settings.limits[0].widgets[1].colorRanges == .usage)
    }
}

@Suite struct SettingsTests {
    func kinds(_ limit: LimitSettings) -> [WidgetKind] { limit.activeWidgets.map(\.kind) }

    @Test func everyLimitHasEveryWidgetOnce() {
        for limit in AppSettings().limits {
            #expect(Set(limit.widgets.map(\.kind)) == Set(WidgetKind.allCases))
            #expect(limit.widgets.count == WidgetKind.allCases.count)
        }
    }

    @Test func toggleAddsAtTheEndAndRemoves() {
        var limit = LimitSettings(window: .fiveHour)
        limit.toggle(.ring)
        #expect(kinds(limit) == [.label, .percent, .timeLeft, .ring])
        limit.toggle(.percent)
        #expect(kinds(limit) == [.label, .timeLeft, .ring])
        #expect(limit.widgets.count == WidgetKind.allCases.count)
    }

    @Test func moveReordersOnlyWhatIsOn() {
        var limit = LimitSettings(window: .fiveHour)
        limit.move(.timeLeft, to: 0)
        #expect(kinds(limit) == [.timeLeft, .label, .percent])
        limit.move(.timeLeft, to: 99)
        #expect(kinds(limit) == [.label, .percent, .timeLeft])
        let before = limit
        limit.move(.pace, to: 0)
        #expect(limit == before)
    }

    @Test func optionsKeepTheirPlaceAndCannotTurnAWidgetOff() {
        var limit = LimitSettings(window: .fiveHour)
        var percent = BarWidget(.percent, on: false)
        percent.direction = .left
        limit.replaceOptions(with: percent)
        #expect(kinds(limit) == [.label, .percent, .timeLeft])
        #expect(limit.activeWidgets[1].direction == .left)
    }

    @Test func aNewModelLimitIsAddedOnceAndOff() {
        var settings = AppSettings()
        let wasAdded = settings.addMissingLimits([.weekly, .weeklyModel("Fable")])
        #expect(wasAdded)
        #expect(settings.limits.map(\.window) == [.fiveHour, .weekly, .weeklyModel("Fable")])
        #expect(settings.limits[2].on == false)
        let wasAddedAgain = settings.addMissingLimits([.weeklyModel("Fable")])
        #expect(!wasAddedAgain)
    }

    @Test func roundTrips() throws {
        var settings = AppSettings()
        settings.limits[0].toggle(.pace)
        settings.limits[0].move(.pace, to: 0)
        let decoded = try AppSettings.decode(settings.encoded())
        #expect(decoded.limits == settings.limits)
        #expect(try decoded.encoded() == settings.encoded())
    }

    @Test func aShortHandWrittenFileGetsDefaults() throws {
        let settings = try AppSettings.decode(Data(#"""
        {"refreshMinutes": 0, "limits": [
          {"window": "weekly:Fable", "widgets": [{"kind": "pace"}, {"kind": "ring"}, {"kind": "pace"}]}, {"window": "weekly:Fable"}
        ]}
        """#.utf8))
        #expect(settings.refreshMinutes == 1)
        #expect(settings.limits.count == 1)
        #expect(settings.limits[0].label == "Fable")
        #expect(kinds(settings.limits[0]) == [.pace, .ring])
    }

    @Test func aBadValueSaysWhereItIs() {
        let error = #expect(throws: AppSettings.Unreadable.self) {
            try AppSettings.decode(Data(#"{"limits": [{"window": "weekly", "widgets": [{"kind": "banana"}]}]}"#.utf8))
        }
        #expect(error?.errorDescription?.contains("limits[0].widgets[0].kind") == true)
    }
}

@Suite struct CLITests {
    func fakeClaude(_ script: String) throws -> (path: String, folder: URL) {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "claude")
        try Data("#!/bin/sh\n\(script)\n".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        return (file.path, folder)
    }

    @Test func returnsTheResultText() async throws {
        let fake = try fakeClaude(#"echo '{"is_error":false,"result":"Current session: 9% used"}'"#)
        #expect(try await ClaudeCLI.usageText(claudePath: fake.path, workingDirectory: fake.folder) == "Current session: 9% used")
    }

    @Test func reportsErrorsAndGarbage() async throws {
        let failing = try fakeClaude(#"echo '{"is_error":true,"result":"Not logged in"}'; exit 1"#)
        await #expect(throws: ClaudeCLI.Failure.reported("Not logged in")) {
            try await ClaudeCLI.usageText(claudePath: failing.path, workingDirectory: failing.folder)
        }
        let garbage = try fakeClaude("echo nope; exit 3")
        await #expect(throws: ClaudeCLI.Failure.badOutput(exitCode: 3, said: "nope")) {
            try await ClaudeCLI.usageText(claudePath: garbage.path, workingDirectory: garbage.folder)
        }
    }

    @Test func aCrashShowsWhatClaudeCodePrinted() async throws {
        let crash = try fakeClaude(#"""
        printf 'node:internal/modules/cjs/loader:1228\n  throw err;\n\n\033[31mError: Cannot find module "x"\033[0m\n    at Module._load\n' >&2; exit 1
        """#)
        await #expect(throws: ClaudeCLI.Failure.badOutput(exitCode: 1, said: #"Error: Cannot find module "x""#)) {
            try await ClaudeCLI.usageText(claudePath: crash.path, workingDirectory: crash.folder)
        }
        // More than a pipe holds, which must not block; and no word "error", so the last line counts.
        let noisy = try fakeClaude("yes warning | head -n 50000 >&2; echo 'env: node: No such file or directory' >&2; exit 127")
        await #expect(throws: ClaudeCLI.Failure.badOutput(exitCode: 127, said: "env: node: No such file or directory")) {
            try await ClaudeCLI.usageText(claudePath: noisy.path, workingDirectory: noisy.folder, timeout: 10)
        }
        let silent = try fakeClaude("exit 9")
        await #expect(throws: ClaudeCLI.Failure.badOutput(exitCode: 9, said: "")) {
            try await ClaudeCLI.usageText(claudePath: silent.path, workingDirectory: silent.folder)
        }
    }

    @Test func warningsDoNotSpoilAGoodAnswer() async throws {
        let fake = try fakeClaude(#"echo 'Error: ignore me' >&2; echo '{"is_error":false,"result":"fine"}'"#)
        #expect(try await ClaudeCLI.usageText(claudePath: fake.path, workingDirectory: fake.folder) == "fine")
    }

    @Test func givesUpOnAHungProcess() async throws {
        let fake = try fakeClaude("exec sleep 20")
        await #expect(throws: ClaudeCLI.Failure.timedOut) {
            try await ClaudeCLI.usageText(claudePath: fake.path, workingDirectory: fake.folder, timeout: 0.5)
        }
    }

    @Test func aWrongCustomPathIsNotSilentlyReplaced() {
        #expect(throws: ClaudeCLI.Failure.notExecutable("/nope/claude")) {
            try ClaudeCLI.locate(customPath: "/nope/claude")
        }
        #expect(throws: ClaudeCLI.Failure.notFound) {
            // Only true where Claude Code is not installed system-wide.
            guard !FileManager.default.isExecutableFile(atPath: "/opt/homebrew/bin/claude"),
                  !FileManager.default.isExecutableFile(atPath: "/usr/local/bin/claude") else { throw ClaudeCLI.Failure.notFound }
            _ = try ClaudeCLI.locate(customPath: "", home: "/nope")
        }
    }
}
