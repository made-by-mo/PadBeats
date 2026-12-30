import AppKit
import ApplicationServices
import CMultitouchSupport
import Foundation
import os

public protocol EventTapControlling: AnyObject {
    var isAccessibilityTrusted: Bool { get }
    var isTapActive: Bool { get }
    func promptForAccessibility()
    func enableTap(
        onEscPanic: @escaping () -> Void,
        isWatchdogExpired: @escaping () -> Bool
    ) -> Bool
    func disableTap()
    func setMouseCursorAssociated(_ associated: Bool)
}

public final class SystemEventTapAdapter: EventTapControlling {
    public var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    public private(set) var isTapActive: Bool = false

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var onEscPanic: (() -> Void)?
    private var isWatchdogExpired: (() -> Bool)?

    public init() {}

    deinit {
        disableTap()
        setMouseCursorAssociated(true)
    }

    public func promptForAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    public func setMouseCursorAssociated(_ associated: Bool) {
        CGAssociateMouseAndMouseCursorPosition(associated ? 1 : 0)
    }

    public func enableTap(
        onEscPanic: @escaping () -> Void,
        isWatchdogExpired: @escaping () -> Bool
    ) -> Bool {
        disableTap()
        guard isAccessibilityTrusted else { return false }

        self.onEscPanic = onEscPanic
        self.isWatchdogExpired = isWatchdogExpired

        var mask: CGEventMask = 0
        mask |= (1 << CGEventType.mouseMoved.rawValue)
        mask |= (1 << CGEventType.leftMouseDown.rawValue)
        mask |= (1 << CGEventType.leftMouseUp.rawValue)
        mask |= (1 << CGEventType.leftMouseDragged.rawValue)
        mask |= (1 << CGEventType.rightMouseDown.rawValue)
        mask |= (1 << CGEventType.rightMouseUp.rawValue)
        mask |= (1 << CGEventType.rightMouseDragged.rawValue)
        mask |= (1 << CGEventType.otherMouseDown.rawValue)
        mask |= (1 << CGEventType.otherMouseUp.rawValue)
        mask |= (1 << CGEventType.otherMouseDragged.rawValue)
        mask |= (1 << CGEventType.scrollWheel.rawValue)
        mask |= (UInt64(1) << 29) // gesture
        mask |= (UInt64(1) << 34) // pressure

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: Self.tapCallback,
            userInfo: refcon
        ) else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
        isTapActive = true
        return true
    }

    public func disableTap() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        isTapActive = false
        onEscPanic = nil
        isWatchdogExpired = nil
    }

    private func handleEvent(
        type: CGEventType,
        event: CGEvent
    ) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let expired = isWatchdogExpired, expired() {
                CGAssociateMouseAndMouseCursorPosition(1)
                pb_mt_emergency_restore_now()
                onEscPanic?()
                return Unmanaged.passUnretained(event)
            }
            if let tap = eventTap, isTapActive {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        if let expired = isWatchdogExpired, expired() {
            CGAssociateMouseAndMouseCursorPosition(1)
            pb_mt_emergency_restore_now()
            onEscPanic?()
            return Unmanaged.passUnretained(event)
        }

        if CGEventSource.keyState(.combinedSessionState, key: 53) { // Esc panic release
            CGAssociateMouseAndMouseCursorPosition(1)
            pb_mt_emergency_restore_now()
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: false)
            }
            isTapActive = false
            let panic = onEscPanic
            DispatchQueue.main.async {
                panic?()
            }
            return Unmanaged.passUnretained(event)
        }

        // Swallow pointer movement, clicks, drags, scroll, and Force Click pressure.
        return nil
    }

    private static let tapCallback: CGEventTapCallBack = { _, type, event, refcon in
        guard let refcon else { return Unmanaged.passUnretained(event) }
        let adapter = Unmanaged<SystemEventTapAdapter>.fromOpaque(refcon).takeUnretainedValue()
        return adapter.handleEvent(type: type, event: event)
    }
}

public final class TrackpadCaptureManager {
    public static let watchdogTimeoutSeconds: Double = 2.0

    public var onLockStateChanged: ((Bool) -> Void)?

    public private(set) var isLocked: Bool = false
    public var isAccessibilityTrusted: Bool { eventTap.isAccessibilityTrusted }

    private let hapticEngine: HapticActuating
    private let eventTap: EventTapControlling
    private let notificationCenter: NotificationCenter
    private let nowProvider: () -> Double

    private var lock = os_unfair_lock_s()
    private var lastHeartbeat: Double = 0
    private var heartbeatTimer: Timer?
    private var observers: [NSObjectProtocol] = []

    public init(
        hapticEngine: HapticActuating,
        eventTap: EventTapControlling = SystemEventTapAdapter(),
        notificationCenter: NotificationCenter = .default,
        nowProvider: @escaping () -> Double = { CFAbsoluteTimeGetCurrent() }
    ) {
        self.hapticEngine = hapticEngine
        self.eventTap = eventTap
        self.notificationCenter = notificationCenter
        self.nowProvider = nowProvider
        self.lastHeartbeat = nowProvider()

        let resign = notificationCenter.addObserver(
            forName: NSApplication.willResignActiveNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.unlockDrumMode()
        }
        let terminate = notificationCenter.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.unlockDrumMode()
        }
        observers = [resign, terminate]
    }

    deinit {
        unlockDrumMode()
        for obs in observers {
            notificationCenter.removeObserver(obs)
        }
    }

    public func promptForAccessibilityPermission() {
        eventTap.promptForAccessibility()
    }

    public func revealAppInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    public func upgradeTapIfTrustedWhileLocked() {
        guard isLocked, !eventTap.isTapActive, eventTap.isAccessibilityTrusted else { return }
        let enabled = eventTap.enableTap(
            onEscPanic: { [weak self] in
                self?.unlockDrumMode()
            },
            isWatchdogExpired: { [weak self] in
                guard let self else { return true }
                return self.isWatchdogExpired()
            }
        )
        if enabled {
            eventTap.setMouseCursorAssociated(false)
        }
    }

    public func refreshHeartbeat() {
        let now = nowProvider()
        os_unfair_lock_lock(&lock)
        lastHeartbeat = now
        os_unfair_lock_unlock(&lock)
    }

    public func isWatchdogExpired(now: Double? = nil) -> Bool {
        let current = now ?? nowProvider()
        os_unfair_lock_lock(&lock)
        let last = lastHeartbeat
        os_unfair_lock_unlock(&lock)
        return (current - last) > Self.watchdogTimeoutSeconds
    }

    public func toggleDrumMode() {
        if isLocked {
            unlockDrumMode()
        } else {
            lockDrumMode()
        }
    }

    public func lockDrumMode() {
        refreshHeartbeat()
        guard !isLocked else { return }

        isLocked = true
        hapticEngine.setSystemForceClickSuppressed(true)

        if eventTap.isAccessibilityTrusted {
            let enabled = eventTap.enableTap(
                onEscPanic: { [weak self] in
                    self?.unlockDrumMode()
                },
                isWatchdogExpired: { [weak self] in
                    guard let self else { return true }
                    return self.isWatchdogExpired()
                }
            )
            if enabled {
                eventTap.setMouseCursorAssociated(false)
            }
        }

        startHeartbeatTimer()
        onLockStateChanged?(true)
    }

    public func unlockDrumMode() {
        stopHeartbeatTimer()
        let wasLocked = isLocked
        isLocked = false

        eventTap.disableTap()
        eventTap.setMouseCursorAssociated(true)
        hapticEngine.setSystemForceClickSuppressed(false)

        if wasLocked {
            onLockStateChanged?(false)
        }
    }

    private func startHeartbeatTimer() {
        stopHeartbeatTimer()
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.refreshHeartbeat()
            if self.isLocked && CGEventSource.keyState(.combinedSessionState, key: 53) {
                self.unlockDrumMode()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        heartbeatTimer = timer
    }

    private func stopHeartbeatTimer() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
    }
}
