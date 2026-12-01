import Foundation
import ReconnectedCore

let help = """
reconnected — timed macOS keep-awake sessions

Usage:
  reconnected start <duration> [--interval <duration>] [--distance <points>] [--no-mouse]
  reconnected restart <duration> [--interval <duration>] [--distance <points>] [--no-mouse]
  reconnected status [--json]
  reconnected stop
  reconnected configure       Request background mouse permission
  reconnected permissions     Show manual setup instructions
  reconnected --help | --version

Durations: 6h, 1h30m, 45m, 1.5h, 30s (at least 1s, at most 365d).
Mouse defaults: every 30s, distance 1 screen point. Interval: 1s–1d; distance: 1–100.
Runs in the background until the deadline, stop, logout, or reboot.
Mouse mode requires Device Control and Data Access (Accessibility) permission; --no-mouse only prevents idle sleep.
Application presence (including Teams) is not guaranteed.
"""

do {
    let args = Array(CommandLine.arguments.dropFirst())
    if args == ["_request-permission"] {
        requestWorkerPermission()
        exit(0)
    }
    if args.first == "_worker" {
        guard args.count == 2 else { throw AppError("Invalid worker invocation.") }
        let worker = try Worker(paths: Paths(root: args[1]))
        try worker.run()
    }
    let options = try Options.parse(args)
    switch options.action {
    case "help": print(help)
    case "version": print("reconnected 0.1.1")
    case "configure": try configure()
    case "permissions":
        print("Executable to authorize: \(try executablePath())")
        print("Open System Settings > Privacy & Security > Device Control and Data Access (Accessibility on older macOS versions).")
        print("Add the executable above and enable it. Background sessions check its permission when they start.")
        print("The launching terminal does not need mouse-control permission.")
    default:
        let paths = try Paths()
        let lock = try FileLock(paths.file("control.lock"))
        try withExtendedLifetime(lock) {
            let session = Session(paths: paths)
            switch options.action {
            case "start", "restart": try session.start(options)
            case "stop": try session.stop(); print("Stopped. No reconnected session is running.")
            case "status":
                let state = try session.status()
                if options.json {
                    let encoder = JSONEncoder()
                    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                    print(String(decoding: try encoder.encode(state), as: UTF8.self))
                } else if state.running {
                    print("Running until \(state.endsAt ?? "unknown") (\(state.remainingSeconds ?? 0)s remaining).")
                    print("Mouse movement: \(state.mouse == true ? "on" : "off").")
                } else { print("No session is running.") }
            default: throw AppError("Unknown command.")
            }
        }
    }
} catch {
    fputs("error: \(error.localizedDescription)\n", stderr)
    exit(1)
}
