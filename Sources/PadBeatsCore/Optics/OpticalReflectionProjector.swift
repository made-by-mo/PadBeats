import CoreGraphics
import Foundation

public struct MacBookGeometry: Equatable, Sendable {
    public var displayWidthMM: Double
    public var displayHeightMM: Double
    public var bezelOffsetMM: Double
    public var trackpadWidthMM: Double
    public var trackpadHeightMM: Double
    public var trackpadTopYMM: Double

    /// Verified MacBook Pro 16" (`Mac17,8`) physical dimensions.
    public init(
        displayWidthMM: Double = 344.2447,
        displayHeightMM: Double = 222.5239,
        bezelOffsetMM: Double = 15.0,
        trackpadWidthMM: Double = 154.32,
        trackpadHeightMM: Double = 94.46,
        trackpadTopYMM: Double = 141.0
    ) {
        self.displayWidthMM = displayWidthMM
        self.displayHeightMM = displayHeightMM
        self.bezelOffsetMM = bezelOffsetMM
        self.trackpadWidthMM = trackpadWidthMM
        self.trackpadHeightMM = trackpadHeightMM
        self.trackpadTopYMM = trackpadTopYMM
    }

    public static func forDisplay(sizeMM: CGSize) -> MacBookGeometry {
        let w = sizeMM.width > 100 ? Double(sizeMM.width) : 344.2447
        let h = sizeMM.height > 80 ? Double(sizeMM.height) : 222.5239
        // Adapt gracefully for 14" MacBook Pro decks while preserving exact 16" Mac17,8 constants.
        if w < 320.0 {
            return MacBookGeometry(
                displayWidthMM: w,
                displayHeightMM: h,
                bezelOffsetMM: 14.0,
                trackpadWidthMM: 135.0,
                trackpadHeightMM: 83.0,
                trackpadTopYMM: 132.0
            )
        }
        return MacBookGeometry(
            displayWidthMM: w,
            displayHeightMM: h,
            bezelOffsetMM: 15.0,
            trackpadWidthMM: 154.32,
            trackpadHeightMM: 94.46,
            trackpadTopYMM: 141.0
        )
    }
}

/// Closed-form 3D planar-mirror ray-tracer mapping normalized trackpad points
/// `(u ∈ [0,1] left→right, v ∈ [0,1] hinge→palm)` directly onto the built-in display.
public struct OpticalReflectionProjector: Equatable, Sendable {
    public var geometry: MacBookGeometry
    public var posture: ViewerPosture
    public var topMarginPt: Double

    public init(
        geometry: MacBookGeometry = MacBookGeometry(),
        posture: ViewerPosture = ViewerPosture(),
        topMarginPt: Double = 16.0
    ) {
        self.geometry = geometry
        self.posture = posture.clamped()
        self.topMarginPt = topMarginPt
    }

    public func projectTrackpadPoint(
        u: Double,
        v: Double,
        lidAngleDegrees: Double,
        screenSizePt: CGSize
    ) -> CGPoint {
        let safeW = max(1.0, Double(screenSizePt.width))
        let safeH = max(1.0, Double(screenSizePt.height))
        let ptPerMMX = safeW / max(1.0, geometry.displayWidthMM)
        let ptPerMMY = safeH / max(1.0, geometry.displayHeightMM)

        let clampedDeg = max(44.0, min(74.0, lidAngleDegrees))
        let theta = clampedDeg * .pi / 180.0
        let cosT = cos(theta)
        let sinT = sin(theta)

        let yEye = posture.eyeDistanceMM
        let zEye = posture.eyeHeightMM

        // Soft top-bezel clamping so the Hit Line stays strictly visible at steeper lid angles.
        let sMaxVisible = geometry.bezelOffsetMM + geometry.displayHeightMM - (topMarginPt / ptPerMMY)
        let yMaxDenom = max(1.0, zEye + sMaxVisible * sinT)
        let yMaxForTopBezel = sMaxVisible * (zEye * cosT + yEye * sinT) / yMaxDenom
        let yEnd = min(
            geometry.trackpadTopYMM + geometry.trackpadHeightMM,
            max(geometry.trackpadTopYMM + 35.0, yMaxForTopBezel)
        )

        let cu = max(0.0, min(1.0, u))
        let cv = max(0.0, min(1.0, v))
        let xP = (cu - 0.5) * geometry.trackpadWidthMM
        let yP = geometry.trackpadTopYMM + cv * (yEnd - geometry.trackpadTopYMM)

        let denom = max(40.0, zEye * cosT + (yEye - yP) * sinT)
        let t = (yP * sinT) / denom
        let s = (yP * zEye) / denom
        let xScr = (1.0 + t) * xP

        let px = safeW * 0.5 + xScr * ptPerMMX
        let rawPy = safeH - (s - geometry.bezelOffsetMM) * ptPerMMY
        let py = max(topMarginPt - 2.0, min(safeH - 2.0, rawPy))

        return CGPoint(x: px, y: py)
    }

    /// Returns a 4-corner perspective quad `[TL(u0,v0), TR(u1,v0), BR(u1,v1), BL(u0,v1)]`.
    public func projectQuad(
        u0: Double,
        u1: Double,
        v0: Double,
        v1: Double,
        lidAngleDegrees: Double,
        screenSizePt: CGSize
    ) -> [CGPoint] {
        [
            projectTrackpadPoint(u: u0, v: v0, lidAngleDegrees: lidAngleDegrees, screenSizePt: screenSizePt),
            projectTrackpadPoint(u: u1, v: v0, lidAngleDegrees: lidAngleDegrees, screenSizePt: screenSizePt),
            projectTrackpadPoint(u: u1, v: v1, lidAngleDegrees: lidAngleDegrees, screenSizePt: screenSizePt),
            projectTrackpadPoint(u: u0, v: v1, lidAngleDegrees: lidAngleDegrees, screenSizePt: screenSizePt)
        ]
    }

    public func boundingRect(lidAngleDegrees: Double, screenSizePt: CGSize) -> CGRect {
        let pts = projectQuad(u0: 0, u1: 1, v0: 0, v1: 1, lidAngleDegrees: lidAngleDegrees, screenSizePt: screenSizePt)
        var minX = CGFloat.greatestFiniteMagnitude
        var maxX = -CGFloat.greatestFiniteMagnitude
        var minY = CGFloat.greatestFiniteMagnitude
        var maxY = -CGFloat.greatestFiniteMagnitude
        for p in pts {
            minX = min(minX, p.x)
            maxX = max(maxX, p.x)
            minY = min(minY, p.y)
            maxY = max(maxY, p.y)
        }
        return CGRect(x: minX, y: minY, width: max(1, maxX - minX), height: max(1, maxY - minY))
    }
}
