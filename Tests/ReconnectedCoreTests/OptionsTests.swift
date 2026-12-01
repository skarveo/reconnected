import XCTest
@testable import ReconnectedCore

final class OptionsTests: XCTestCase {
    func testCompositeAndDecimalDurations() throws {
        for (text, seconds) in [("6h", 21600.0), ("1h30m", 5400), ("1.5h", 5400), ("2m5s", 125), ("1d2h", 93600), ("0.5s", 0.5)] {
            XCTAssertEqual(try Duration.parse(text), seconds, accuracy: 0.0001, text)
        }
    }
    func testInvalidDurationsCannotStartAnAccidentalLongSession() {
        for input in ["", "6", "0s", "-1h", "NaNh", "infh", "1h junk", "1h2", "1e3h", "1h1h", "30m1h", "1.5h30m", "999999999999999999999d", "366d"] {
            XCTAssertThrowsError(try Duration.parse(input), input)
        }
    }
    func testStartOptionsAndDefaults() throws {
        let defaults = try Options.parse(["start", "6h"])
        XCTAssertEqual(defaults.duration, 21600)
        XCTAssertEqual(defaults.interval, 30)
        XCTAssertEqual(defaults.distance, 1)
        XCTAssertTrue(defaults.mouse)
        let custom = try Options.parse(["restart", "1h30m", "--interval", "5s", "--distance", "2", "--no-mouse"])
        XCTAssertEqual(custom.action, "restart")
        XCTAssertEqual(custom.duration, 5400)
        XCTAssertEqual(custom.interval, 5)
        XCTAssertEqual(custom.distance, 2)
        XCTAssertFalse(custom.mouse)
    }
    func testRejectInvalidCommandsBeforeChangingAnySession() {
        for args in [["start"], ["start", "0s"], ["restart", "6h", "--interval", "0.5s"], ["start", "1h", "--distance", "0"], ["start", "1h", "--distance", "101"], ["start", "1h", "--distance", "nan"], ["start", "1h", "--wat"], ["start", "1h", "--interval"], ["stop", "6h"], ["status", "--no-mouse"], ["start", "1h", "--no-mouse", "--no-mouse"]] {
            XCTAssertThrowsError(try Options.parse(args), args.joined(separator: " "))
        }
    }
    func testSubsecondSessionIsRejectedBeforeRestart() throws {
        XCTAssertThrowsError(try Options.parse(["restart", "0.000000001s", "--no-mouse"]))
        XCTAssertThrowsError(try Options.parse(["start", "0.5s"]))
        XCTAssertEqual(try Options.parse(["start", "1s"]).duration, 1)
    }
    func testStatusJSONAndHelp() throws {
        XCTAssertTrue(try Options.parse(["status", "--json"]).json)
        XCTAssertEqual(try Options.parse([]).action, "help")
        XCTAssertEqual(try Options.parse(["--help"]).action, "help")
        XCTAssertEqual(try Options.parse(["start", "--help"]).action, "help")
        XCTAssertEqual(try Options.parse(["--version"]).action, "version")
    }
}
