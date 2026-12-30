import AppKit
import CMultitouchSupport
import Foundation
import os

public protocol HapticActuating: AnyObject {
    var isActuatorOpen: Bool { get }
    var hitHapticsEnabled: Bool { get set }
    func firePadHit(velocity: UInt8)
    func fireTileHit(velocity: UInt8, judgement: HitJudgement, isPowerBonus: Bool)
    func fireMissThud()
    func fireMetronomeBeat(isDownbeat: Bool)
    func fireSubtleBeatPulse(isDownbeat: Bool)
    func setSystemForceClickSuppressed(_ suppressed: Bool)
}

public extension HapticActuating {
    func fireTileHit(velocity: UInt8, judgement: HitJudgement, isPowerBonus: Bool) {
        firePadHit(velocity: velocity)
    }

    func fireMissThud() {}

    func fireSubtleBeatPulse(isDownbeat: Bool) {}
}

public final class HapticEngine: HapticActuating {
    public var hitHapticsEnabled: Bool {
        get {
            os_unfair_lock_lock(&lock)
            let v = _hitHapticsEnabled
            os_unfair_lock_unlock(&lock)
            return v
        }
        set {
            os_unfair_lock_lock(&lock)
            _hitHapticsEnabled = newValue
            os_unfair_lock_unlock(&lock)
        }
    }

    public private(set) var isActuatorOpen: Bool {
        get {
            os_unfair_lock_lock(&lock)
            let v = _isActuatorOpen
            os_unfair_lock_unlock(&lock)
            return v
        }
        set {
            os_unfair_lock_lock(&lock)
            _isActuatorOpen = newValue
            os_unfair_lock_unlock(&lock)
        }
    }

    private var lock = os_unfair_lock_s()
    private var actuator: MTActuator?
    private var _isActuatorOpen: Bool = false
    private var _hitHapticsEnabled: Bool = true
    private var _systemSuppressed: Bool = false
    private let pulseQueue = DispatchQueue(label: "com.padbeats.haptics", qos: .userInteractive)

    public init() {}

    deinit {
        close()
    }

    @discardableResult
    public func open(actuator rawActuator: MTActuator?) -> Bool {
        close()
        guard let rawActuator else { return false }

        let openResult = pb_mt_actuator_open(rawActuator)
        let isOpen = (openResult == 0) || pb_mt_actuator_is_open(rawActuator)
        guard isOpen else { return false }

        os_unfair_lock_lock(&lock)
        actuator = rawActuator
        _isActuatorOpen = true
        _systemSuppressed = false
        os_unfair_lock_unlock(&lock)

        pb_mt_set_emergency_actuator(rawActuator, false)
        return true
    }

    public func close() {
        os_unfair_lock_lock(&lock)
        let current = actuator
        let wasSuppressed = _systemSuppressed
        actuator = nil
        _isActuatorOpen = false
        _systemSuppressed = false
        os_unfair_lock_unlock(&lock)

        if let current {
            if wasSuppressed {
                _ = pb_mt_actuator_set_system_actuations_enabled(current, true)
            }
            pb_mt_set_emergency_actuator(nil, false)
            _ = pb_mt_actuator_close(current)
        }
    }

    public func firePadHit(velocity: UInt8) {
        fireTileHit(velocity: velocity, judgement: .perfect, isPowerBonus: false)
    }

    public func fireTileHit(velocity: UInt8, judgement: HitJudgement, isPowerBonus: Bool) {
        os_unfair_lock_lock(&lock)
        let enabled = _hitHapticsEnabled
        let current = actuator
        let open = _isActuatorOpen
        os_unfair_lock_unlock(&lock)

        guard enabled else { return }

        let norm = Float(max(1, min(127, velocity))) / 127.0
        let actuationID: Int32
        let gain: Float

        if isPowerBonus {
            actuationID = 6
            gain = 1.85
        } else if judgement == .perfect {
            actuationID = 6
            gain = 0.55 + norm * 1.00
        } else {
            actuationID = 3
            gain = 0.45 + norm * 0.65
        }

        if open, let current {
            _ = pb_mt_actuator_actuate(current, actuationID, 0, gain, gain)
        } else {
            DispatchQueue.main.async {
                let pattern: NSHapticFeedbackManager.FeedbackPattern = (isPowerBonus || velocity >= 85) ? .levelChange : .generic
                NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
            }
        }
    }

    public func fireMissThud() {
        os_unfair_lock_lock(&lock)
        let enabled = _hitHapticsEnabled
        let current = actuator
        let open = _isActuatorOpen
        os_unfair_lock_unlock(&lock)

        guard enabled else { return }

        if open, let current {
            _ = pb_mt_actuator_actuate(current, 4, 0, 0.90, 0.90)
            pulseQueue.asyncAfter(deadline: .now() + .milliseconds(38)) { [weak self] in
                guard let self else { return }
                os_unfair_lock_lock(&self.lock)
                let stillOpen = self._isActuatorOpen
                let act = self.actuator
                os_unfair_lock_unlock(&self.lock)
                if stillOpen, let act {
                    _ = pb_mt_actuator_actuate(act, 4, 0, 0.65, 0.65)
                }
            }
        } else {
            DispatchQueue.main.async {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
        }
    }

    public func fireMetronomeBeat(isDownbeat: Bool) {
        os_unfair_lock_lock(&lock)
        let current = actuator
        let open = _isActuatorOpen
        os_unfair_lock_unlock(&lock)

        let actuationID: Int32 = isDownbeat ? 6 : 3
        let gain: Float = isDownbeat ? 1.40 : 0.60

        if open, let current {
            _ = pb_mt_actuator_actuate(current, actuationID, 0, gain, gain)
        } else {
            DispatchQueue.main.async {
                let pattern: NSHapticFeedbackManager.FeedbackPattern = isDownbeat ? .levelChange : .alignment
                NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
            }
        }
    }

    public func fireSubtleBeatPulse(isDownbeat: Bool) {
        os_unfair_lock_lock(&lock)
        let enabled = _hitHapticsEnabled
        let current = actuator
        let open = _isActuatorOpen
        os_unfair_lock_unlock(&lock)

        guard enabled else { return }

        let gain: Float = isDownbeat ? 0.36 : 0.20
        if open, let current {
            _ = pb_mt_actuator_actuate(current, 3, 0, gain, gain)
        }
    }

    public func setSystemForceClickSuppressed(_ suppressed: Bool) {
        os_unfair_lock_lock(&lock)
        let current = actuator
        let open = _isActuatorOpen
        _systemSuppressed = suppressed
        os_unfair_lock_unlock(&lock)

        guard open, let current else { return }
        pb_mt_set_emergency_actuator(current, suppressed)
        _ = pb_mt_actuator_set_system_actuations_enabled(current, !suppressed)
    }
}
