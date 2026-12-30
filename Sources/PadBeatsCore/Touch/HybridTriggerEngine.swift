import CMultitouchSupport
import Foundation

public struct HybridTriggerEngine: Sendable {
    public struct Config: Sendable {
        public var onsetWindowSeconds: Double
        public var forceOnsetWindowSeconds: Double
        public var pressTriggerThresholdGrams: Float
        public var pressReleaseHysteresisGrams: Float
        public var laneDebounceSeconds: Double
        public var staleTimeoutSeconds: Double
        public var minimumActiveZ: Float
        public var enableForceRetrigger: Bool

        public init(
            onsetWindowSeconds: Double = 0.006,
            forceOnsetWindowSeconds: Double = 0.005,
            pressTriggerThresholdGrams: Float = 135.0,
            pressReleaseHysteresisGrams: Float = 65.0,
            laneDebounceSeconds: Double = 0.075,
            staleTimeoutSeconds: Double = 0.060,
            minimumActiveZ: Float = 0.05,
            enableForceRetrigger: Bool = false
        ) {
            self.onsetWindowSeconds = onsetWindowSeconds
            self.forceOnsetWindowSeconds = forceOnsetWindowSeconds
            self.pressTriggerThresholdGrams = pressTriggerThresholdGrams
            self.pressReleaseHysteresisGrams = pressReleaseHysteresisGrams
            self.laneDebounceSeconds = laneDebounceSeconds
            self.staleTimeoutSeconds = staleTimeoutSeconds
            self.minimumActiveZ = minimumActiveZ
            self.enableForceRetrigger = enableForceRetrigger
        }
    }

    private enum FingerPhase {
        case onsetWindow(startTime: Double, peakZ: Float, peakArea: Float, peakForce: Float, maxDZdt: Float)
        case resting(armedForForcePress: Bool)
        case forceOnset(startTime: Double, peakForce: Float, maxDFdt: Float)
    }

    private struct FingerSlot {
        var inUse: Bool = false
        var fingerKey: Int32 = 0
        var laneIndex: Int = 0
        var phase: FingerPhase = .resting(armedForForcePress: false)
        var lastZ: Float = 0
        var lastForce: Float = 0
        var lastSeenTime: Double = 0
        var seenInCurrentFrame: Bool = false
    }

    public let config: Config
    public let laneMapper: LaneGridMapper

    private var slots: [FingerSlot]
    private var lastLaneTriggerTime: [Double]

    public init(config: Config = Config(), laneMapper: LaneGridMapper = LaneGridMapper()) {
        self.config = config
        self.laneMapper = laneMapper
        self.slots = Array(repeating: FingerSlot(), count: 32)
        self.lastLaneTriggerTime = Array(repeating: -10.0, count: 4)
    }

    public mutating func reset() {
        for i in 0..<slots.count {
            slots[i].inUse = false
        }
        for i in 0..<lastLaneTriggerTime.count {
            lastLaneTriggerTime[i] = -10.0
        }
    }

    public mutating func processFrame(
        contacts: [TouchContactSample],
        timestamp: Double,
        layout: LaneLayout,
        curve: VelocityCurve
    ) -> [LaneTapEvent] {
        var output: [LaneTapEvent] = []
        output.reserveCapacity(8)
        processFrame(contacts: contacts, timestamp: timestamp, layout: layout, curve: curve, into: &output)
        return output
    }

    public mutating func processFrame(
        contacts: [TouchContactSample],
        timestamp: Double,
        layout: LaneLayout,
        curve: VelocityCurve,
        into outputTaps: inout [LaneTapEvent]
    ) {
        outputTaps.removeAll(keepingCapacity: true)

        for i in 0..<slots.count {
            slots[i].seenInCurrentFrame = false
        }

        for contact in contacts {
            let contactTime = contact.timestamp > 0 ? contact.timestamp : timestamp
            // Strict physical glass contact only — prevents hover/linger stages from firing ghost taps.
            let isTouchActive =
                contact.stage == Int32(PBMTStageMakeTouch.rawValue) ||
                contact.stage == Int32(PBMTStageTouching.rawValue)

            let isTouchBreaking = contact.stage >= Int32(PBMTStageBreakTouch.rawValue)

            if let slotIndex = findSlot(for: contact.fingerKey) {
                slots[slotIndex].seenInCurrentFrame = true
                let dt = max(0.001, contactTime - slots[slotIndex].lastSeenTime)
                let area = max(0.0, contact.majorRadiusMM * contact.minorRadiusMM)
                let dZdt = max(0.0, (contact.zTotal - slots[slotIndex].lastZ) / Float(dt))
                let dFdt = max(0.0, (contact.forceGrams - slots[slotIndex].lastForce) / Float(dt))

                if let mappedLane = laneMapper.map(
                    x: contact.normalizedX,
                    layout: layout,
                    latchedLane: slots[slotIndex].laneIndex
                ) {
                    slots[slotIndex].laneIndex = mappedLane
                }

                switch slots[slotIndex].phase {
                case let .onsetWindow(startTime, peakZ, peakArea, peakForce, maxDZdt):
                    let newPeakZ = max(peakZ, contact.zTotal)
                    let newPeakArea = max(peakArea, area)
                    let newPeakForce = max(peakForce, contact.forceGrams)
                    let newMaxDZdt = max(maxDZdt, dZdt)
                    let elapsed = contactTime - startTime

                    if elapsed >= config.onsetWindowSeconds - 1e-5 || isTouchBreaking {
                        emitTapIfAllowed(
                            lane: slots[slotIndex].laneIndex,
                            peakZ: newPeakZ,
                            peakArea: newPeakArea,
                            peakForce: newPeakForce,
                            maxDZdt: newMaxDZdt,
                            timestamp: contactTime,
                            curve: curve,
                            isForceRetrigger: false,
                            into: &outputTaps
                        )
                        if isTouchBreaking {
                            slots[slotIndex].inUse = false
                        } else {
                            let armForForce = config.enableForceRetrigger &&
                                newPeakForce < config.pressReleaseHysteresisGrams &&
                                contact.forceGrams < config.pressReleaseHysteresisGrams
                            slots[slotIndex].phase = .resting(armedForForcePress: armForForce)
                        }
                    } else {
                        slots[slotIndex].phase = .onsetWindow(
                            startTime: startTime,
                            peakZ: newPeakZ,
                            peakArea: newPeakArea,
                            peakForce: newPeakForce,
                            maxDZdt: newMaxDZdt
                        )
                    }

                case let .resting(armedForForcePress):
                    if isTouchBreaking || !isTouchActive {
                        slots[slotIndex].inUse = false
                    } else if config.enableForceRetrigger {
                        if !armedForForcePress {
                            if contact.forceGrams < config.pressReleaseHysteresisGrams {
                                slots[slotIndex].phase = .resting(armedForForcePress: true)
                            }
                        } else if contact.forceGrams >= config.pressTriggerThresholdGrams {
                            slots[slotIndex].phase = .forceOnset(
                                startTime: contactTime,
                                peakForce: contact.forceGrams,
                                maxDFdt: dFdt
                            )
                        }
                    }

                case let .forceOnset(startTime, peakForce, maxDFdt):
                    let newPeakForce = max(peakForce, contact.forceGrams)
                    let newMaxDFdt = max(maxDFdt, dFdt)
                    let elapsed = contactTime - startTime

                    if elapsed >= config.forceOnsetWindowSeconds - 1e-5 || isTouchBreaking {
                        emitForceTapIfAllowed(
                            lane: slots[slotIndex].laneIndex,
                            peakForce: newPeakForce,
                            maxDFdt: newMaxDFdt,
                            timestamp: contactTime,
                            curve: curve,
                            into: &outputTaps
                        )
                        if isTouchBreaking {
                            slots[slotIndex].inUse = false
                        } else {
                            slots[slotIndex].phase = .resting(armedForForcePress: false)
                        }
                    } else {
                        slots[slotIndex].phase = .forceOnset(
                            startTime: startTime,
                            peakForce: newPeakForce,
                            maxDFdt: newMaxDFdt
                        )
                    }
                }

                if slots[slotIndex].inUse {
                    slots[slotIndex].lastZ = contact.zTotal
                    slots[slotIndex].lastForce = contact.forceGrams
                    slots[slotIndex].lastSeenTime = contactTime
                }
            } else if isTouchActive {
                guard let laneIndex = laneMapper.map(
                    x: contact.normalizedX,
                    layout: layout,
                    latchedLane: nil
                ), let freeIdx = findFreeSlot() else {
                    continue
                }
                let area = max(0.0, contact.majorRadiusMM * contact.minorRadiusMM)
                slots[freeIdx] = FingerSlot(
                    inUse: true,
                    fingerKey: contact.fingerKey,
                    laneIndex: laneIndex,
                    phase: .onsetWindow(
                        startTime: contactTime,
                        peakZ: max(0.0, contact.zTotal),
                        peakArea: area,
                        peakForce: max(0.0, contact.forceGrams),
                        maxDZdt: 0.0
                    ),
                    lastZ: max(0.0, contact.zTotal),
                    lastForce: max(0.0, contact.forceGrams),
                    lastSeenTime: contactTime,
                    seenInCurrentFrame: true
                )
            }
        }

        for i in 0..<slots.count where slots[i].inUse && !slots[i].seenInCurrentFrame {
            switch slots[i].phase {
            case let .onsetWindow(_, peakZ, peakArea, peakForce, maxDZdt):
                emitTapIfAllowed(
                    lane: slots[i].laneIndex,
                    peakZ: peakZ,
                    peakArea: peakArea,
                    peakForce: peakForce,
                    maxDZdt: maxDZdt,
                    timestamp: timestamp,
                    curve: curve,
                    isForceRetrigger: false,
                    into: &outputTaps
                )
                slots[i].inUse = false

            case let .forceOnset(_, peakForce, maxDFdt):
                emitForceTapIfAllowed(
                    lane: slots[i].laneIndex,
                    peakForce: peakForce,
                    maxDFdt: maxDFdt,
                    timestamp: timestamp,
                    curve: curve,
                    into: &outputTaps
                )
                slots[i].inUse = false

            case .resting:
                if timestamp - slots[i].lastSeenTime >= config.staleTimeoutSeconds {
                    slots[i].inUse = false
                }
            }
        }
    }

    public func latchedLane(for fingerKey: Int32) -> Int? {
        for slot in slots where slot.inUse && slot.fingerKey == fingerKey {
            return slot.laneIndex
        }
        return nil
    }

    private func findSlot(for fingerKey: Int32) -> Int? {
        for i in 0..<slots.count where slots[i].inUse && slots[i].fingerKey == fingerKey {
            return i
        }
        return nil
    }

    private func findFreeSlot() -> Int? {
        for i in 0..<slots.count where !slots[i].inUse {
            return i
        }
        return nil
    }

    private mutating func emitTapIfAllowed(
        lane: Int,
        peakZ: Float,
        peakArea: Float,
        peakForce: Float,
        maxDZdt: Float,
        timestamp: Double,
        curve: VelocityCurve,
        isForceRetrigger: Bool,
        into outputTaps: inout [LaneTapEvent]
    ) {
        guard lane >= 0 && lane < lastLaneTriggerTime.count else { return }
        guard timestamp - lastLaneTriggerTime[lane] >= config.laneDebounceSeconds else { return }
        lastLaneTriggerTime[lane] = timestamp

        let zNorm = Self.clamp01((peakZ - 0.15) / 1.85)
        let areaNorm = Self.clamp01((peakArea - 12.0) / 75.0)
        let forceNorm = Self.clamp01(peakForce / 240.0)
        let slopeNorm = Self.clamp01(maxDZdt / 140.0)

        let capacitiveEnergy = 0.45 * zNorm + 0.25 * areaNorm + 0.30 * slopeNorm
        let forceAssistedEnergy = 0.55 * forceNorm + 0.30 * zNorm + 0.15 * slopeNorm
        let combined = max(0.05, min(1.0, max(capacitiveEnergy, forceAssistedEnergy)))
        let velocity = curve.mapToVelocity(combined)

        outputTaps.append(
            LaneTapEvent(
                lane: lane,
                velocity: velocity,
                peakForceGrams: peakForce,
                timestamp: timestamp,
                isForceRetrigger: isForceRetrigger
            )
        )
    }

    private mutating func emitForceTapIfAllowed(
        lane: Int,
        peakForce: Float,
        maxDFdt: Float,
        timestamp: Double,
        curve: VelocityCurve,
        into outputTaps: inout [LaneTapEvent]
    ) {
        guard lane >= 0 && lane < lastLaneTriggerTime.count else { return }
        guard timestamp - lastLaneTriggerTime[lane] >= config.laneDebounceSeconds else { return }
        lastLaneTriggerTime[lane] = timestamp

        let forceNorm = Self.clamp01((peakForce - 95.0) / 260.0)
        let slopeNorm = Self.clamp01(maxDFdt / 2200.0)
        let combined = max(0.30, min(1.0, 0.60 * forceNorm + 0.40 * slopeNorm))
        let velocity = curve.mapToVelocity(combined)

        outputTaps.append(
            LaneTapEvent(
                lane: lane,
                velocity: velocity,
                peakForceGrams: peakForce,
                timestamp: timestamp,
                isForceRetrigger: true
            )
        )
    }

    @inline(__always)
    private static func clamp01(_ value: Float) -> Float {
        max(0.0, min(1.0, value))
    }
}
