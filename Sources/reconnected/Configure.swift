import AppKit
import CoreGraphics
import Foundation

// launchd starts this mode in the same GUI domain as the normal mouse worker.
func requestWorkerPermission() {
    if !CGPreflightPostEventAccess() {
        _ = CGRequestPostEventAccess()
    }
    print(CGPreflightPostEventAccess() ? "granted" : "pending")
}

func configure() throws {
    let executable = try executablePath()
    let label = "local.reconnected.configure." + UUID().uuidString
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(label)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                           attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: directory) }

    let result = directory.appendingPathComponent("result")
    let plist = directory.appendingPathComponent("job.plist")
    let job: [String: Any] = [
        "Label": label, "ProgramArguments": [executable, "_request-permission"],
        "ProcessType": "Interactive", "RunAtLoad": true, "StandardOutPath": result.path
    ]
    try PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0).write(to: plist)
    let domain = "gui/\(getuid())"
    let launched = try launchctl(["bootstrap", domain, plist.path])
    guard launched.code == 0 else {
        throw AppError("Could not launch permission setup in your macOS login session. \(launched.output)")
    }
    defer { _ = try? launchctl(["bootout", "\(domain)/\(label)"]) }

    print("Checking mouse permission for \(executable). Approve the macOS request if prompted.")
    fflush(stdout)
    let deadline = ProcessInfo.processInfo.systemUptime + 60
    while ProcessInfo.processInfo.systemUptime < deadline {
        let reply = (try? String(contentsOf: result, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        if reply == "granted" {
            print("Mouse permission is enabled. You can start a session.")
            return
        }
        if reply == "pending" {
            if let pane = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                _ = NSWorkspace.shared.open(pane)
            }
            throw AppError("Approval is pending. Enable \(executable) in System Settings > Privacy & Security > Device Control and Data Access (Accessibility on older versions). Run reconnected configure again to verify.")
        }
        Thread.sleep(forTimeInterval: 0.1)
    }
    throw AppError("Permission setup timed out. Check System Settings for a macOS approval request, then run reconnected configure again.")
}
