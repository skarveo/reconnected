import Foundation
import CoreGraphics

/// Tracks observed user motion without treating our own out-and-back movement as input.
public struct PointerActivity {
    private var expectedPosition: CGPoint
    private var lastUserMovement: TimeInterval

    public init(position: CGPoint, lastUserMovement: TimeInterval) {
        expectedPosition = position
        self.lastUserMovement = lastUserMovement
    }

    public mutating func noteOwnMove(to point: CGPoint) { expectedPosition = point }

    public mutating func observe(_ point: CGPoint, at time: TimeInterval) {
        if point.x != expectedPosition.x || point.y != expectedPosition.y { lastUserMovement = time }
        expectedPosition = point
    }

    public func canMove(at time: TimeInterval) -> Bool { time - lastUserMovement >= 2 }
}
