import Foundation

public struct LaneGridMapper: Sendable {
    public var gutterMargin: Float
    public var hysteresisMargin: Float

    public init(gutterMargin: Float = 0.015, hysteresisMargin: Float = 0.030) {
        self.gutterMargin = gutterMargin
        self.hysteresisMargin = hysteresisMargin
    }

    /// Maps normalized horizontal trackpad position (`x ∈ [0.0, 1.0]`, left→right)
    /// into equal vertical lanes (`0..<layout.laneCount`).
    /// Vertical position `y` is intentionally ignored so fingers can strike anywhere along each lane strip.
    public func map(x rawX: Float, layout: LaneLayout, latchedLane: Int? = nil) -> Int? {
        let x = max(0.0, min(1.0, rawX))
        let count = layout.laneCount
        let laneWidth = 1.0 / Float(count)

        if let latchedLane, latchedLane >= 0 && latchedLane < count {
            let minX = max(0.0, Float(latchedLane) * laneWidth - hysteresisMargin)
            let maxX = min(1.0, Float(latchedLane + 1) * laneWidth + hysteresisMargin)
            if x >= minX && x <= maxX {
                return latchedLane
            }
        }

        if gutterMargin > 0 && count > 1 {
            for split in 1..<count {
                let splitX = Float(split) * laneWidth
                if abs(x - splitX) < gutterMargin {
                    return nil
                }
            }
        }

        return min(count - 1, max(0, Int(x * Float(count))))
    }
}
