import XCTest
@testable import ReconnectedCore

final class PointerActivityTests: XCTestCase {
    func testSyntheticMovementDoesNotDelayNextScheduledMove() {
        var activity = PointerActivity(position: CGPoint(x: 10, y: 20), lastUserMovement: 0)
        XCTAssertTrue(activity.canMove(at: 10))
        activity.noteOwnMove(to: CGPoint(x: 11, y: 20))
        activity.observe(CGPoint(x: 11, y: 20), at: 10.1)
        activity.noteOwnMove(to: CGPoint(x: 10, y: 20))
        activity.observe(CGPoint(x: 10, y: 20), at: 10.2)
        XCTAssertTrue(activity.canMove(at: 11))
    }
    func testPhysicalMovementPausesUntilUserHasBeenIdle() {
        var activity = PointerActivity(position: CGPoint(x: 10, y: 20), lastUserMovement: 0)
        activity.observe(CGPoint(x: 40, y: 60), at: 10)
        XCTAssertFalse(activity.canMove(at: 10))
        XCTAssertFalse(activity.canMove(at: 11.99))
        XCTAssertTrue(activity.canMove(at: 12))
        activity.observe(CGPoint(x: 41, y: 60), at: 12)
        XCTAssertFalse(activity.canMove(at: 12))
    }
}
