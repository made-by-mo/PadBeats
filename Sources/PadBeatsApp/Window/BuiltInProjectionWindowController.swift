import AppKit
import CoreGraphics
import Foundation
import SwiftUI

final class ProjectionWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

struct BuiltInDisplayInfo: Sendable {
    var found: Bool
    var screenSizePt: CGSize
    var screenSizeMM: CGSize
    var displayID: CGDirectDisplayID
}

@MainActor
final class BuiltInProjectionWindowController: NSObject, NSWindowDelegate {
    var onFullScreenChanged: ((Bool) -> Void)?

    var isFullScreen: Bool {
        window.styleMask.contains(.fullScreen)
    }

    private let window: ProjectionWindow
    private let hostingView: NSHostingView<AnyView>

    static func locateBuiltInScreen() -> (screen: NSScreen?, info: BuiltInDisplayInfo) {
        let screens = NSScreen.screens
        let builtIn = screens.first { screen in
            guard let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value else {
                return false
            }
            return CGDisplayIsBuiltin(id) != 0
        }
        let target = builtIn ?? NSScreen.main
        if let target,
           let id = (target.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value {
            let mm = CGDisplayScreenSize(id)
            return (
                target,
                BuiltInDisplayInfo(
                    found: builtIn != nil,
                    screenSizePt: target.frame.size,
                    screenSizeMM: mm.width > 10 ? mm : CGSize(width: 344.2447, height: 222.5239),
                    displayID: id
                )
            )
        }
        return (
            nil,
            BuiltInDisplayInfo(
                found: false,
                screenSizePt: CGSize(width: 1728, height: 1117),
                screenSizeMM: CGSize(width: 344.2447, height: 222.5239),
                displayID: 0
            )
        )
    }

    init<Content: View>(rootView: Content) {
        let (targetScreen, _) = Self.locateBuiltInScreen()
        let windowSize = NSSize(width: 1060, height: 700)
        let origin: NSPoint
        if let vis = targetScreen?.visibleFrame {
            origin = NSPoint(x: vis.midX - windowSize.width * 0.5, y: vis.midY - windowSize.height * 0.5)
        } else {
            origin = NSPoint(x: 120, y: 120)
        }

        self.window = ProjectionWindow(
            contentRect: NSRect(origin: origin, size: windowSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        self.hostingView = NSHostingView(rootView: AnyView(rootView))
        super.init()

        self.window.delegate = self
        self.window.contentView = hostingView
        self.window.title = "PadBeats"
        self.window.backgroundColor = .black
        self.window.titlebarAppearsTransparent = true
        self.window.isOpaque = true
        self.window.level = .normal
        self.window.isReleasedWhenClosed = false
        self.window.minSize = NSSize(width: 880, height: 600)
        self.window.collectionBehavior = [.fullScreenPrimary]
    }

    func showLauncherWindow() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func enterBuiltInFullscreen() {
        if isFullScreen {
            onFullScreenChanged?(true)
            return
        }
        // Move window onto the built-in Liquid Retina XDR display before entering native macOS fullscreen
        // so external displays stay completely untouched.
        if let (builtInScreen, _) = Optional(Self.locateBuiltInScreen()), let screen = builtInScreen {
            let vis = screen.visibleFrame
            let size = NSSize(width: min(1060, vis.width - 40), height: min(700, vis.height - 40))
            let origin = NSPoint(x: vis.midX - size.width * 0.5, y: vis.midY - size.height * 0.5)
            window.setFrame(NSRect(origin: origin, size: size), display: true)
        }
        window.makeKeyAndOrderFront(nil)
        window.toggleFullScreen(nil)
    }

    func exitFullscreenIfNeeded() {
        guard isFullScreen else { return }
        window.toggleFullScreen(nil)
    }

    // MARK: - NSWindowDelegate

    func windowDidEnterFullScreen(_ notification: Notification) {
        onFullScreenChanged?(true)
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        onFullScreenChanged?(false)
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.terminate(nil)
    }
}
