import CMultitouchSupport
import CoreFoundation
import Foundation
import os

public protocol TouchFrameSource: AnyObject {
    var isFrameworkAvailable: Bool { get }
    var connectedDeviceCount: Int { get }
    var hasForceTouch: Bool { get }
    var onLaneTap: ((LaneTapEvent) -> Void)? { get set }
    func start()
    func stop()
    func snapshotActiveContacts() -> [ActiveFingerVisual]
}

public final class MultitouchManager: TouchFrameSource {
    public var onLaneTap: ((LaneTapEvent) -> Void)?

    public private(set) var isFrameworkAvailable: Bool = false
    public private(set) var connectedDeviceCount: Int = 0
    public private(set) var hasForceTouch: Bool = false
    public private(set) var primaryActuatorRef: MTActuator?

    private var deviceListRef: CFArray?
    private var devices: [MTDeviceRef] = []
    private var isRunning = false

    private var lock = os_unfair_lock_s()
    private var layout: LaneLayout = .lanes4
    private var velocityCurve: VelocityCurve = .linear
    private var triggerEngine = HybridTriggerEngine()

    private var sampleScratch: [TouchContactSample] = []
    private var tapScratch: [LaneTapEvent] = []
    private var activeVisualsScratch: [ActiveFingerVisual] = []

    private let laneMapper = LaneGridMapper()

    public init() {
        sampleScratch.reserveCapacity(32)
        tapScratch.reserveCapacity(16)
        activeVisualsScratch.reserveCapacity(32)
        isFrameworkAvailable = pb_mt_is_available()
    }

    deinit {
        stop()
    }

    public func setLayout(_ newLayout: LaneLayout) {
        os_unfair_lock_lock(&lock)
        layout = newLayout
        triggerEngine.reset()
        os_unfair_lock_unlock(&lock)
    }

    public func setVelocityCurve(_ newCurve: VelocityCurve) {
        os_unfair_lock_lock(&lock)
        velocityCurve = newCurve
        os_unfair_lock_unlock(&lock)
    }

    public func resetTriggers() {
        os_unfair_lock_lock(&lock)
        triggerEngine.reset()
        os_unfair_lock_unlock(&lock)
    }

    public func start() {
        guard !isRunning else { return }
        isFrameworkAvailable = pb_mt_is_available()
        guard isFrameworkAvailable else { return }

        guard let list = pb_mt_create_device_list() else {
            connectedDeviceCount = 0
            hasForceTouch = false
            primaryActuatorRef = nil
            return
        }

        let count = CFArrayGetCount(list)
        var foundDevices: [MTDeviceRef] = []
        foundDevices.reserveCapacity(count)

        var anyForce = false
        var bestActuator: MTActuator?
        var bestIsBuiltIn = false

        for idx in 0..<count {
            guard let rawPtr = CFArrayGetValueAtIndex(list, idx) else { continue }
            let dev = UnsafeMutableRawPointer(mutating: rawPtr)
            foundDevices.append(dev)

            let supportsForce = pb_mt_device_supports_force(dev)
            let supportsActuation = pb_mt_device_supports_actuation(dev)
            let isBuiltIn = pb_mt_device_is_builtin(dev)
            if supportsForce { anyForce = true }

            if supportsActuation, let actuator = pb_mt_device_get_actuator(dev) {
                if bestActuator == nil || (isBuiltIn && !bestIsBuiltIn) {
                    bestActuator = actuator.takeUnretainedValue()
                    bestIsBuiltIn = isBuiltIn
                }
            }
        }

        deviceListRef = list
        devices = foundDevices
        connectedDeviceCount = foundDevices.count
        hasForceTouch = anyForce
        primaryActuatorRef = bestActuator

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        for dev in devices {
            pb_mt_register_contact_callback(dev, Self.contactFrameCallback, selfPtr)
            pb_mt_device_start(dev, 0)
        }
        isRunning = true
    }

    public func stop() {
        guard isRunning else { return }
        for dev in devices {
            pb_mt_unregister_contact_callback(dev, Self.contactFrameCallback)
            pb_mt_device_stop(dev)
        }
        devices.removeAll()
        deviceListRef = nil
        primaryActuatorRef = nil
        isRunning = false

        os_unfair_lock_lock(&lock)
        activeVisualsScratch.removeAll(keepingCapacity: true)
        triggerEngine.reset()
        os_unfair_lock_unlock(&lock)
    }

    public func snapshotActiveContacts() -> [ActiveFingerVisual] {
        os_unfair_lock_lock(&lock)
        let copy = activeVisualsScratch
        os_unfair_lock_unlock(&lock)
        return copy
    }

    private func handleFrame(
        device: MTDeviceRef?,
        contactsPtr: UnsafePointer<MTContactRaw>?,
        numContacts: Int32,
        timestamp: Double
    ) {
        let entryTime = CFAbsoluteTimeGetCurrent()
        let count = max(0, min(32, Int(numContacts)))

        os_unfair_lock_lock(&lock)

        var deviceIndex: Int32 = 0
        if let device {
            for i in 0..<devices.count where devices[i] == device {
                deviceIndex = Int32(i)
                break
            }
        }

        sampleScratch.removeAll(keepingCapacity: true)
        activeVisualsScratch.removeAll(keepingCapacity: true)

        if count > 0, let contactsPtr {
            let buffer = UnsafeBufferPointer(start: contactsPtr, count: count)
            for raw in buffer {
                let sample = TouchContactSample(
                    raw: raw,
                    deviceIndex: deviceIndex,
                    timestampOverride: timestamp > 0 ? timestamp : entryTime
                )
                sampleScratch.append(sample)
            }
        }

        let currentLayout = layout
        let currentCurve = velocityCurve
        triggerEngine.processFrame(
            contacts: sampleScratch,
            timestamp: timestamp > 0 ? timestamp : entryTime,
            layout: currentLayout,
            curve: currentCurve,
            into: &tapScratch
        )

        for sample in sampleScratch {
            let isTouching = sample.stage >= Int32(PBMTStageMakeTouch.rawValue) &&
                sample.stage <= Int32(PBMTStageTouching.rawValue)
            guard isTouching || sample.zTotal > 0.05 else { continue }
            let latched = triggerEngine.latchedLane(for: sample.fingerKey)
            let laneIndex = laneMapper.map(
                x: sample.normalizedX,
                layout: currentLayout,
                latchedLane: latched
            )
            activeVisualsScratch.append(
                ActiveFingerVisual(
                    id: sample.fingerKey,
                    normalizedX: sample.normalizedX,
                    normalizedY: sample.normalizedY,
                    forceGrams: sample.forceGrams,
                    zTotal: sample.zTotal,
                    laneIndex: laneIndex
                )
            )
        }

        let latencyMs = max(0.0, (CFAbsoluteTimeGetCurrent() - entryTime) * 1000.0)
        let tapsCopy = tapScratch
        let callback = onLaneTap

        os_unfair_lock_unlock(&lock)

        if let callback, !tapsCopy.isEmpty {
            for var tap in tapsCopy {
                tap.processingLatencyMs = latencyMs
                callback(tap)
            }
        }
    }

    private static let contactFrameCallback: PBMTContactFrameCallback = {
        device, contacts, numContacts, timestamp, _, refcon in
        guard let refcon else { return }
        let manager = Unmanaged<MultitouchManager>.fromOpaque(refcon).takeUnretainedValue()
        manager.handleFrame(
            device: device,
            contactsPtr: contacts,
            numContacts: numContacts,
            timestamp: timestamp
        )
    }
}
