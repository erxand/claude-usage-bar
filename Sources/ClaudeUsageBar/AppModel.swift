import AppKit
import UsageCore

/// The app's state: settings, usage numbers, and the work that keeps both current.
@MainActor
final class AppModel: ObservableObject {
    @Published var settings = AppSettings() {
        didSet { if !isLoadingSettings { scheduleSave() } }
    }
    @Published private(set) var tracker = UsageTracker()
    @Published private(set) var refreshError: String?
    @Published private(set) var settingsError: String?
    @Published private(set) var isRefreshing = false
    /// Moves forward with a timer, so that countdowns redraw.
    @Published private(set) var now = Date()

    let folder: URL
    var settingsFile: URL { folder.appending(path: "settings.json") }
    private var statusLineFile: URL { folder.appending(path: "statusline.json") }

    private var watcher: FileWatcher?
    private var timer: Timer?
    private var saveTask: Task<Void, Never>?
    private var isLoadingSettings = false
    private var settingsOnDisk: Data?
    private var statusLineOnDisk: Data?
    private var lastAttempt = Date.distantPast
    private var failuresInARow = 0

    init(folder: URL = URL.homeDirectory.appending(path: ".claude-usage-bar")) {
        self.folder = folder
    }

    func start() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            settingsError = "Cannot create \(folder.path): \(error.localizedDescription)"
        }
        if FileManager.default.fileExists(atPath: settingsFile.path) {
            loadSettings()
        } else {
            saveSettings()
        }
        loadStatusLine()
        watcher = FileWatcher(folder: folder) { [weak self] in
            self?.loadSettings()
            self?.loadStatusLine()
        }
        let timer = Timer(timeInterval: 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        refresh()
    }

    // MARK: Usage

    var windows: [WindowID: UsageWindow] { tracker.windows }

    func isStale(_ window: UsageWindow) -> Bool {
        now.timeIntervalSince(window.updatedAt) > settings.staleAfterMinutes * 60
    }

    /// True when the menu bar should warn that its numbers cannot be trusted.
    var needsAttention: Bool {
        if windows.isEmpty { return refreshError != nil }
        return settings.limits.contains { $0.on && windows[$0.window].map(isStale) ?? false }
    }

    private func tick() {
        now = Date()
        // After a failure, try again after 1, 2, 4... minutes, but never less often than the setting says.
        let normal = settings.refreshMinutes * 60
        let wait = failuresInARow == 0 ? normal : min(normal, 60 * pow(2, Double(failuresInARow - 1)))
        let aWindowJustReset = windows.values.contains { window in
            window.resetsAt.map { $0 > lastAttempt && $0.addingTimeInterval(5) < now } ?? false
        }
        if now.timeIntervalSince(lastAttempt) >= wait || aWindowJustReset { refresh() }
    }

    func refreshIfOlder(than seconds: TimeInterval) {
        if Date().timeIntervalSince(lastAttempt) > seconds { refresh() }
    }

    func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        lastAttempt = Date()
        let customPath = settings.claudePath
        let folder = folder
        Task {
            do {
                let path = try ClaudeCLI.locate(customPath: customPath)
                let text = try await ClaudeCLI.usageText(claudePath: path, workingDirectory: folder)
                tracker.apply(poll: try UsageTextParser.parse(text, now: Date()))
                refreshError = nil
                failuresInARow = 0
                addReportedLimits()
            } catch {
                refreshError = error.localizedDescription
                failuresInARow += 1
            }
            now = Date()
            isRefreshing = false
        }
    }

    /// A model can get its own limit at any time; it then shows up in Settings by itself.
    private func addReportedLimits() {
        var updated = settings
        if updated.addMissingLimits(windows.keys) { settings = updated }
    }

    private func loadStatusLine() {
        guard settings.useStatusLine, let data = try? Data(contentsOf: statusLineFile), data != statusLineOnDisk else { return }
        statusLineOnDisk = data
        // Another session may be half way through writing it; the next write brings the next chance.
        guard let reading = try? StatusLineReading(json: data) else { return }
        tracker.apply(statusLine: reading)
        now = Date()
    }

    // MARK: Settings

    private func loadSettings() {
        guard let data = try? Data(contentsOf: settingsFile), data != settingsOnDisk else { return }
        settingsOnDisk = data
        do {
            let loaded = try AppSettings.decode(data)
            isLoadingSettings = true
            settings = loaded
            isLoadingSettings = false
            settingsError = nil
            addReportedLimits()
        } catch {
            settingsError = error.localizedDescription
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            self?.saveSettings()
        }
    }

    /// Writes a change that is still waiting, for example when the app quits.
    func saveNow() {
        if saveTask != nil { saveSettings() }
    }

    private func saveSettings() {
        saveTask?.cancel()
        saveTask = nil
        do {
            if settingsError != nil, let broken = settingsOnDisk {
                // A hand edit that could not be read is still the user's work: keep a copy.
                try broken.write(to: folder.appending(path: "settings.unreadable.json"))
            }
            let data = try settings.encoded()
            try data.write(to: settingsFile, options: .atomic)
            settingsOnDisk = data
            settingsError = nil
        } catch {
            settingsError = "Settings were not saved: \(error.localizedDescription)"
        }
    }

    func resetSettings() {
        settings = AppSettings()
        addReportedLimits()
    }

    /// For snapshots only.
    func loadSample(_ windows: [WindowID: UsageWindow], limits: [LimitSettings], now: Date) {
        isLoadingSettings = true
        settings.limits = limits
        isLoadingSettings = false
        tracker = UsageTracker()
        tracker.apply(poll: windows)
        self.now = now
    }
}
