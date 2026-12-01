import Foundation
import ReconnectedCore
import Darwin

struct Configuration: Codable {
    let id: UUID
    let deadline: Date
    let mouse: Bool
    let interval: Double
    let distance: Double
}

struct ReadyState: Codable {
    let configuration: Configuration
    let pid: Int32
}

struct Status: Encodable {
    var running = false
    var pid: Int32?
    var endsAt: String?
    var remainingSeconds: Int?
    var mouse: Bool?
    var intervalSeconds: Double?
    var distance: Double?
}

final class Session {
    let paths: Paths
    init(paths: Paths) { self.paths = paths }

    func runningState() throws -> ReadyState? {
        let result = try launchctl(["print", paths.target])
        guard result.code == 0 else { return nil }
        guard let state = try? paths.read(ReadyState.self, from: "ready.json") else { return nil }
        let lines = result.output.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        guard lines.contains("state = running"), lines.contains("pid = \(state.pid)") else { return nil }
        return state
    }

    func status() throws -> Status {
        guard let state = try runningState() else { return Status() }
        return Status(running: true, pid: state.pid,
                      endsAt: ISO8601DateFormatter().string(from: state.configuration.deadline),
                      remainingSeconds: max(0, Int(ceil(state.configuration.deadline.timeIntervalSinceNow))),
                      mouse: state.configuration.mouse, intervalSeconds: state.configuration.interval,
                      distance: state.configuration.distance)
    }

    func stop() throws {
        let existing = try launchctl(["print", paths.target])
        if existing.code == 0 {
            let result = try launchctl(["bootout", paths.target])
            guard result.code == 0 else { throw AppError("Could not stop session: \(result.output)") }
        }
        // Wait for the old worker to finish before allowing its files to be replaced.
        let workerLock = try FileLock(paths.file("worker.lock"))
        withExtendedLifetime(workerLock) {
            try? FileManager.default.removeItem(at: paths.file("ready.json"))
            try? FileManager.default.removeItem(at: paths.file("session.json"))
            try? FileManager.default.removeItem(at: paths.file("job.plist"))
        }
    }

    func start(_ options: Options) throws {
        if options.action == "start", try runningState() != nil {
            throw AppError("A session is already running. Use reconnected restart <duration> to replace it.")
        }
        let executable = try executablePath()
        // Only the launchd worker posts events. Its permission is independent
        // of the terminal hosting this controller and is checked at startup.
        try stop()
        let config = Configuration(id: UUID(), deadline: Date().addingTimeInterval(options.duration),
                                   mouse: options.mouse, interval: options.interval, distance: options.distance)
        try paths.write(config, to: "session.json")
        let log = paths.file("worker.log")
        try Data().write(to: log, options: .atomic)
        let plist: [String: Any] = [
            "Label": paths.label,
            "ProgramArguments": [executable, "_worker", paths.root.path],
            "RunAtLoad": true,
            "KeepAlive": false,
            "ProcessType": "Interactive",
            "ExitTimeOut": 5,
            "StandardOutPath": log.path,
            "StandardErrorPath": log.path
        ]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            .write(to: paths.file("job.plist"), options: .atomic)
        let result = try launchctl(["bootstrap", paths.domain, paths.file("job.plist").path])
        guard result.code == 0 else {
            throw AppError("Could not start the background session. Run from your logged-in macOS account. \(result.output)")
        }
        let timeout = ProcessInfo.processInfo.systemUptime + 8
        while ProcessInfo.processInfo.systemUptime < timeout {
            if let state = try runningState(), state.configuration.id == config.id {
                let formatter = DateFormatter()
                formatter.dateStyle = .medium
                formatter.timeStyle = .medium
                print("Started until \(formatter.string(from: config.deadline)) (\(TimeZone.current.identifier)).")
                print("Mouse movement: \(config.mouse ? "on" : "off"). Run reconnected stop to end early.")
                return
            }
            let diagnostic = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
            if diagnostic.contains("error:") { break }
            Thread.sleep(forTimeInterval: 0.05)
        }
        let diagnostic = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        try stop()
        throw AppError("Background session did not become ready. \(diagnostic.isEmpty ? "See \(log.path)." : diagnostic)")
    }
}

let permissionMessage = "Mouse permission is missing. Run reconnected configure to request permission, authorize the executable under System Settings > Privacy & Security > Device Control and Data Access (Accessibility on older macOS versions), then retry. Use --no-mouse for keep-awake only."
