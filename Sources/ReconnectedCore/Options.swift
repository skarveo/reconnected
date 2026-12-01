import Foundation

public struct InputError: LocalizedError {
    public let message: String
    public var errorDescription: String? { message }
    public init(_ message: String) { self.message = message }
}

public enum Duration {
    public static func parse(_ text: String) throws -> Double {
        let failure = InputError("Invalid duration '\(text)'. Use a positive duration up to 365d, such as 6h, 1h30m, or 30s.")
        guard text.count <= 64 else { throw failure }
        let regex = try NSRegularExpression(pattern: "([0-9]+(?:\\.[0-9]+)?)([dhms])")
        let range = NSRange(text.startIndex..., in: text)
        let matches = regex.matches(in: text, range: range)
        guard !matches.isEmpty else { throw failure }
        let source = text as NSString
        let scales: [String: Double] = ["d": 86400, "h": 3600, "m": 60, "s": 1]
        var offset = 0
        var previousScale = Double.infinity
        var seconds = 0.0
        for (index, match) in matches.enumerated() {
            guard match.range.location == offset else { throw failure }
            let number = source.substring(with: match.range(at: 1))
            guard let value = Double(number), value.isFinite,
                  let scale = scales[source.substring(with: match.range(at: 2))], scale < previousScale,
                  !number.contains(".") || index == matches.count - 1 else { throw failure }
            seconds += value * scale
            previousScale = scale
            offset = NSMaxRange(match.range)
        }
        guard offset == range.length, seconds.isFinite, seconds > 0, seconds <= 31_536_000 else { throw failure }
        return seconds
    }
}

public struct Options {
    public var action = "help"
    public var duration: Double = 0
    public var interval: Double = 30
    public var distance: Double = 1
    public var mouse = true
    public var json = false

    public static func parse(_ args: [String]) throws -> Options {
        var result = Options()
        if args.isEmpty || args.contains("--help") || args == ["-h"] || args == ["help"] { return result }
        if args == ["--version"] || args == ["version"] { result.action = "version"; return result }
        guard let action = args.first, ["start", "restart", "stop", "status", "permissions", "configure"].contains(action) else {
            throw InputError("Unknown command. Run reconnected --help.")
        }
        result.action = action
        if action == "status" {
            guard args.count == 1 || Array(args.dropFirst()) == ["--json"] else { throw InputError("Usage: reconnected status [--json]") }
            result.json = args.count == 2
            return result
        }
        if ["stop", "permissions", "configure"].contains(action) {
            guard args.count == 1 else { throw InputError("Usage: reconnected \(action)") }
            return result
        }
        guard args.count >= 2 else { throw InputError("Missing duration. Usage: reconnected \(action) <duration>") }
        result.duration = try Duration.parse(args[1])
        guard result.duration >= 1 else { throw InputError("Session duration must be at least 1s.") }
        var index = 2
        var seen = Set<String>()
        while index < args.count {
            let flag = args[index]
            guard seen.insert(flag).inserted else { throw InputError("Duplicate option: \(flag)") }
            switch flag {
            case "--no-mouse": result.mouse = false
            case "--interval", "--distance":
                index += 1
                guard index < args.count else { throw InputError("Missing value for \(flag)") }
                if flag == "--interval" {
                    result.interval = try Duration.parse(args[index])
                    guard (1...86400).contains(result.interval) else { throw InputError("Mouse interval must be between 1s and 1d.") }
                } else {
                    guard let distance = Double(args[index]), distance.isFinite,
                          distance.rounded() == distance, (1...100).contains(distance) else {
                        throw InputError("Mouse distance must be a whole number from 1 to 100 points.")
                    }
                    result.distance = distance
                }
            default: throw InputError("Unknown option: \(flag). Run reconnected --help.")
            }
            index += 1
        }
        return result
    }
}
