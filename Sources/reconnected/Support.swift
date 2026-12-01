import Foundation
import CryptoKit
import Darwin

struct AppError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct Paths {
    let root: URL
    let label: String
    var domain: String { "gui/\(getuid())" }
    var target: String { "\(domain)/\(label)" }
    func file(_ name: String) -> URL { root.appendingPathComponent(name) }

    init(root supplied: String? = ProcessInfo.processInfo.environment["RECONNECTED_HOME"]) throws {
        let path = supplied ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/reconnected").path
        guard path.hasPrefix("/") else { throw AppError("RECONNECTED_HOME must be an absolute path.") }
        root = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL.resolvingSymlinksInPath()
        let digest = SHA256.hash(data: Data(root.path.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        label = "local.reconnected.\(digest)"
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        var info = stat()
        guard lstat(root.path, &info) == 0, info.st_uid == getuid(),
              (info.st_mode & S_IFMT) == S_IFDIR else {
            throw AppError("State directory must be a directory owned by your user: \(root.path)")
        }
        guard (info.st_mode & 0o077) == 0 else {
            throw AppError("State directory must be private (mode 700): \(root.path)")
        }
    }

    func write<T: Encodable>(_ value: T, to name: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(value).write(to: file(name), options: .atomic)
    }

    func read<T: Decodable>(_ type: T.Type, from name: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(contentsOf: file(name)))
    }
}

final class FileLock {
    private let descriptor: Int32
    init(_ path: URL, timeout: Double = 15) throws {
        descriptor = open(path.path, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw AppError("Cannot open session lock: \(String(cString: strerror(errno)))") }
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while flock(descriptor, LOCK_EX | LOCK_NB) != 0 {
            guard errno == EWOULDBLOCK, ProcessInfo.processInfo.systemUptime < deadline else {
                close(descriptor)
                throw AppError("Another reconnected command is busy. Try again shortly.")
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
    }
    deinit { flock(descriptor, LOCK_UN); close(descriptor) }
}

struct CommandResult { let code: Int32; let output: String }
func launchctl(_ arguments: [String]) throws -> CommandResult {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
    process.arguments = arguments
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    try process.run()
    let output = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return CommandResult(code: process.terminationStatus, output: String(decoding: output, as: UTF8.self))
}

func executablePath() throws -> String {
    var size: UInt32 = 0
    _ = _NSGetExecutablePath(nil, &size)
    var buffer = [CChar](repeating: 0, count: Int(size))
    guard _NSGetExecutablePath(&buffer, &size) == 0 else { throw AppError("Cannot locate executable.") }
    return URL(fileURLWithPath: String(cString: buffer)).resolvingSymlinksInPath().path
}
