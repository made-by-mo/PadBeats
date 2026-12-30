import Foundation
import IOKit
import IOKit.hid
import os

public enum LidTiltClassifier {
    public static let enterMinDegrees: Double = 50.0
    public static let enterMaxDegrees: Double = 70.0
    public static let holdMinDegrees: Double = 47.0
    public static let holdMaxDegrees: Double = 73.0
    public static let uprightEnterDegrees: Double = 80.0
    public static let uprightExitDegrees: Double = 74.0

    public static func isLidUprightForDirectReading(angle: Double?, previousUpright: Bool) -> Bool {
        guard let angle else { return false }
        return previousUpright ? (angle >= uprightExitDegrees) : (angle >= uprightEnterDegrees)
    }

    public static func classify(angle: Double?, previous: LidTiltZone) -> LidTiltZone {
        guard let angle else { return .sensorUnavailable }

        if previous == .inSweetSpot {
            if angle >= holdMinDegrees && angle <= holdMaxDegrees {
                return .inSweetSpot
            }
        } else if angle >= enterMinDegrees && angle <= enterMaxDegrees {
            return .inSweetSpot
        }

        if angle > (previous == .inSweetSpot ? holdMaxDegrees : enterMaxDegrees) {
            return .tooOpen
        }
        return .tooClosed
    }
}

public final class LidAngleSensor {
    private static let vendorID = 0x05AC
    private static let productID = 0x8104
    private static let usagePage = 0x0020
    private static let usage = 0x008A
    private static let smoothingAlpha = 0.30

    private let queue = DispatchQueue(label: "com.padbeats.lidangle", qos: .utility)
    private var manager: IOHIDManager?
    private var device: IOHIDDevice?
    private var timer: DispatchSourceTimer?

    private var lock = os_unfair_lock_s()
    private var _isAvailable: Bool = false
    private var _rawAngle: Double?
    private var _smoothedAngle: Double?
    private var _zone: LidTiltZone = .sensorUnavailable
    private var isRunning = false

    public init() {}

    deinit {
        stop()
    }

    public static func readCurrentAngleDegreesOnce() -> Double? {
        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        defer { IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone)) }

        let match: [String: Any] = [
            kIOHIDVendorIDKey as String: vendorID,
            kIOHIDProductIDKey as String: productID,
            kIOHIDDeviceUsagePageKey as String: usagePage,
            kIOHIDDeviceUsageKey as String: usage
        ]
        IOHIDManagerSetDeviceMatching(mgr, match as CFDictionary)
        guard IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess,
              let devices = IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice>,
              let dev = devices.first else {
            return nil
        }

        guard IOHIDDeviceOpen(dev, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else {
            return nil
        }
        defer { IOHIDDeviceClose(dev, IOOptionBits(kIOHIDOptionsTypeNone)) }

        return readReport(from: dev)
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true

        queue.async { [weak self] in
            self?.setupHIDAndStartTimer()
        }
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false

        queue.sync {
            timer?.cancel()
            timer = nil
            if let dev = device {
                IOHIDDeviceClose(dev, IOOptionBits(kIOHIDOptionsTypeNone))
                device = nil
            }
            if let mgr = manager {
                IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
                manager = nil
            }
        }
    }

    public func snapshot() -> (available: Bool, rawAngle: Double?, smoothedAngle: Double?, zone: LidTiltZone) {
        os_unfair_lock_lock(&lock)
        let copy = (_isAvailable, _rawAngle, _smoothedAngle, _zone)
        os_unfair_lock_unlock(&lock)
        return copy
    }

    private func setupHIDAndStartTimer() {
        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let match: [String: Any] = [
            kIOHIDVendorIDKey as String: Self.vendorID,
            kIOHIDProductIDKey as String: Self.productID,
            kIOHIDDeviceUsagePageKey as String: Self.usagePage,
            kIOHIDDeviceUsageKey as String: Self.usage
        ]
        IOHIDManagerSetDeviceMatching(mgr, match as CFDictionary)
        guard IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess,
              let devices = IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice>,
              let dev = devices.first,
              IOHIDDeviceOpen(dev, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else {
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
            os_unfair_lock_lock(&lock)
            _isAvailable = false
            _zone = .sensorUnavailable
            os_unfair_lock_unlock(&lock)
            return
        }

        self.manager = mgr
        self.device = dev

        // Read initial sample immediately so the launcher shows the live angle on frame 1.
        pollOnce()

        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + .milliseconds(66), repeating: .milliseconds(66), leeway: .milliseconds(8))
        t.setEventHandler { [weak self] in
            self?.pollOnce()
        }
        timer = t
        t.resume()
    }

    private func pollOnce() {
        guard let dev = device, let raw = Self.readReport(from: dev) else {
            os_unfair_lock_lock(&lock)
            _isAvailable = false
            _zone = .sensorUnavailable
            os_unfair_lock_unlock(&lock)
            return
        }

        os_unfair_lock_lock(&lock)
        let smoothed: Double
        if let prev = _smoothedAngle {
            smoothed = prev + Self.smoothingAlpha * (raw - prev)
        } else {
            smoothed = raw
        }
        let nextZone = LidTiltClassifier.classify(angle: smoothed, previous: _zone)
        _isAvailable = true
        _rawAngle = raw
        _smoothedAngle = smoothed
        _zone = nextZone
        os_unfair_lock_unlock(&lock)
    }

    private static func readReport(from device: IOHIDDevice) -> Double? {
        var report = [UInt8](repeating: 0, count: 8)
        var length = report.count
        let status = IOHIDDeviceGetReport(
            device,
            kIOHIDReportTypeFeature,
            CFIndex(1),
            &report,
            &length
        )
        guard status == kIOReturnSuccess, length >= 3 else {
            return nil
        }
        let rawDegrees = Int(report[1]) | (Int(report[2]) << 8)
        guard rawDegrees >= 0 && rawDegrees <= 180 else {
            return nil
        }
        return Double(rawDegrees)
    }
}
