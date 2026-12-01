import Foundation
import CoreGraphics
import IOKit.pwr_mgt
import Darwin
import ReconnectedCore

final class PowerAssertions {
    private var ids: [IOPMAssertionID] = []
    init() throws {
        for type in [kIOPMAssertionTypePreventUserIdleSystemSleep, kIOPMAssertionTypePreventUserIdleDisplaySleep] {
            var id: IOPMAssertionID = 0
            let result = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                    "reconnected timed session" as CFString, &id)
            guard result == kIOReturnSuccess else {
                release()
                throw AppError("Cannot create power assertion (\(result)).")
            }
            ids.append(id)
        }
    }
    func release() { ids.forEach { _ = IOPMAssertionRelease($0) }; ids.removeAll() }
    deinit { release() }
}

final class Worker {
    let paths: Paths
    let config: Configuration
    let lock: FileLock
    let power: PowerAssertions
    private var timer: DispatchSourceTimer?
    private var signals: [DispatchSourceSignal] = []
    private var nextMovement = Date.distantPast
    private var activity: PointerActivity?

    init(paths: Paths) throws {
        self.paths = paths
        lock = try FileLock(paths.file("worker.lock"), timeout: 2)
        config = try paths.read(Configuration.self, from: "session.json")
        guard config.deadline > Date(), config.interval.isFinite, (1...86400).contains(config.interval),
              config.distance.isFinite, (1...100).contains(config.distance) else {
            throw AppError("Invalid or expired session configuration.")
        }
        if config.mouse && !CGPreflightPostEventAccess() { throw AppError(permissionMessage) }
        power = try PowerAssertions()
    }

    func run() throws -> Never {
        for number in [SIGTERM, SIGINT, SIGHUP] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { self.finish() }
            source.resume()
            signals.append(source)
        }
        try paths.write(ReadyState(configuration: config, pid: getpid()), to: "ready.json")
        let source = DispatchSource.makeTimerSource(queue: .main)
        source.schedule(deadline: .now(), repeating: .milliseconds(200), leeway: .milliseconds(20))
        source.setEventHandler { self.tick() }
        source.resume()
        timer = source
        dispatchMain()
    }

    private func tick() {
        guard Date() < config.deadline else { finish() }
        if config.mouse, let point = CGEvent(source: nil)?.location {
            let uptime = ProcessInfo.processInfo.systemUptime
            if activity == nil {
                let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .mouseMoved)
                activity = PointerActivity(position: point, lastUserMovement: uptime - min(idle, 2))
            }
            activity?.observe(point, at: uptime)
        }
        if config.mouse && Date() >= nextMovement {
            guard CGPreflightPostEventAccess() else {
                fputs("error: Mouse permission was revoked; ending session.\n", stderr)
                finish(code: 1)
            }
            moveMouse()
            nextMovement = Date().addingTimeInterval(config.interval)
        }
    }

    private func moveMouse() {
        // Don't interfere with dragging or a person actively moving the pointer.
        guard !CGEventSource.buttonState(.combinedSessionState, button: .left),
              !CGEventSource.buttonState(.combinedSessionState, button: .right),
              !CGEventSource.buttonState(.combinedSessionState, button: .center),
              activity?.canMove(at: ProcessInfo.processInfo.systemUptime) == true,
              config.deadline.timeIntervalSinceNow > 0.2,
              let original = CGEvent(source: nil)?.location else { return }
        var display: CGDirectDisplayID = 0
        var count: UInt32 = 0
        guard CGGetDisplaysWithPoint(original, 1, &display, &count) == .success, count > 0 else { return }
        let bounds = CGDisplayBounds(display)
        let x = original.x + config.distance < bounds.maxX
            ? original.x + config.distance : max(bounds.minX, original.x - config.distance)
        let moved = CGPoint(x: x, y: original.y)
        guard let event = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: moved, mouseButton: .left) else { return }
        activity?.noteOwnMove(to: moved)
        event.post(tap: .cghidEventTap)
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(100)) {
            guard Date() < self.config.deadline,
                  let current = CGEvent(source: nil)?.location,
                  abs(current.x - moved.x) < 0.01, abs(current.y - moved.y) < 0.01,
                  !CGEventSource.buttonState(.combinedSessionState, button: .left),
                  !CGEventSource.buttonState(.combinedSessionState, button: .right),
                  !CGEventSource.buttonState(.combinedSessionState, button: .center) else { return }
            self.activity?.noteOwnMove(to: original)
            CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: original, mouseButton: .left)?.post(tap: .cghidEventTap)
        }
    }

    private func finish(code: Int32 = 0) -> Never {
        power.release()
        if let state = try? paths.read(ReadyState.self, from: "ready.json"), state.configuration.id == config.id {
            try? FileManager.default.removeItem(at: paths.file("ready.json"))
        }
        exit(code)
    }
}
