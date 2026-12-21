import Foundation

/// Asks the installed Claude Code for its usage. Claude Code does its own sign-in,
/// so this app never sees a token or cookie.
public enum ClaudeCLI {
    public enum Failure: Error, LocalizedError, Equatable {
        case notFound
        case notExecutable(String)
        case timedOut
        case badOutput(exitCode: Int32)
        case reported(String)

        public var errorDescription: String? {
            switch self {
            case .notFound: "Claude Code was not found. Set its path in Settings."
            case .notExecutable(let path): "There is no program at \(path). Check the path in Settings."
            case .timedOut: "Claude Code took too long to answer."
            case .badOutput(let code): "Claude Code gave no readable answer (exit code \(code))."
            case .reported(let message): "Claude Code reported: \(message)"
            }
        }
    }

    /// No settings, hooks, plugins or MCP servers, and no saved session: just the usage numbers.
    static let arguments = [
        "-p", "/usage", "--output-format", "json",
        "--no-session-persistence", "--setting-sources", "", "--strict-mcp-config",
    ]

    public static func locate(customPath: String, home: String = NSHomeDirectory()) throws -> String {
        let files = FileManager.default
        let custom = customPath.trimmingCharacters(in: .whitespaces)
        if !custom.isEmpty {
            let path = (custom as NSString).expandingTildeInPath
            guard files.isExecutableFile(atPath: path) else { throw Failure.notExecutable(path) }
            return path
        }
        let candidates = [
            "\(home)/.local/bin/claude", "\(home)/.claude/local/claude",
            "/opt/homebrew/bin/claude", "/usr/local/bin/claude",
        ]
        guard let found = candidates.first(where: files.isExecutableFile) else { throw Failure.notFound }
        return found
    }

    /// The text `/usage` prints.
    public static func usageText(claudePath: String, workingDirectory: URL, timeout: TimeInterval = 30) async throws -> String {
        let (output, exitCode) = try await run(claudePath, in: workingDirectory, timeout: timeout)
        guard let answer = try? JSONDecoder().decode(Answer.self, from: output) else {
            throw Failure.badOutput(exitCode: exitCode)
        }
        if answer.is_error == true { throw Failure.reported(String((answer.result ?? "unknown error").prefix(160))) }
        return answer.result ?? ""
    }

    private struct Answer: Decodable {
        var result: String?
        var is_error: Bool?
    }

    private static func run(_ path: String, in directory: URL, timeout: TimeInterval) async throws -> (Data, Int32) {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: path)
                process.arguments = arguments
                process.currentDirectoryURL = directory
                process.environment = environment(claudePath: path)
                process.standardInput = FileHandle.nullDevice
                process.standardError = FileHandle.nullDevice
                let output = Pipe()
                process.standardOutput = output
                do { try process.run() } catch {
                    continuation.resume(throwing: error)
                    return
                }

                let pid = process.processIdentifier
                let killer = DispatchWorkItem { kill(pid, SIGKILL) }
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: killer)
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                killer.cancel()

                if process.terminationReason == .uncaughtSignal, process.terminationStatus == SIGKILL {
                    continuation.resume(throwing: Failure.timedOut)
                } else {
                    continuation.resume(returning: (data, process.terminationStatus))
                }
            }
        }
    }

    /// A small fixed environment, so an API key or other Claude setting in the parent's
    /// environment cannot switch the answer to a different account.
    private static func environment(claudePath: String) -> [String: String] {
        let current = ProcessInfo.processInfo.environment
        var result = ["LANG": "en_US.UTF-8", "HOME": NSHomeDirectory()]
        for name in ["USER", "LOGNAME", "TMPDIR", "SHELL", "CLAUDE_CONFIG_DIR", "HTTPS_PROXY", "NODE_EXTRA_CA_CERTS"] {
            result[name] = current[name]
        }
        let ownFolder = (claudePath as NSString).deletingLastPathComponent
        result["PATH"] = "\(ownFolder):/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        return result
    }
}
