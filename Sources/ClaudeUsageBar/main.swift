import AppKit
import UsageCore

let arguments = CommandLine.arguments

if arguments.contains("--print-usage") {
    // The same check the app makes, in the terminal, for when the menu bar shows a problem.
    do {
        let path = try ClaudeCLI.locate(customPath: "")
        let text = try await ClaudeCLI.usageText(claudePath: path, workingDirectory: .temporaryDirectory)
        let windows = try UsageTextParser.parse(text, now: Date())
        for id in windows.keys.sorted(by: WindowID.displayOrder) {
            guard let window = windows[id] else { continue }
            let reset = window.resetsAt.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "unknown"
            print("\(id.title): \(window.usedPercent)% used, resets \(reset)")
        }
        exit(0)
    } catch {
        print(error.localizedDescription)
        exit(1)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

if let flag = arguments.firstIndex(of: "--snapshots"), arguments.indices.contains(flag + 1) {
    try Snapshots.write(to: URL(fileURLWithPath: arguments[flag + 1]))
    exit(0)
}

if let flag = arguments.firstIndex(of: "--doc-images"), arguments.indices.contains(flag + 1) {
    try DocImages.write(to: URL(fileURLWithPath: arguments[flag + 1]))
    exit(0)
}

let delegate = AppDelegate()
app.delegate = delegate
app.run()
