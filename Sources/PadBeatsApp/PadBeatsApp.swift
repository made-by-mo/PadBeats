import AppKit
import Foundation
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let viewModel = GameViewModel()
    private var windowController: BuiltInProjectionWindowController?
    private var keyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        setupMainMenu()

        let controller = BuiltInProjectionWindowController(
            rootView: ReflectionStageView(viewModel: viewModel)
        )
        self.windowController = controller

        controller.onFullScreenChanged = { [weak self] isFS in
            self?.viewModel.handleWindowFullScreenChanged(isFS)
        }
        viewModel.onRequestEnterFullscreen = { [weak controller] in
            controller?.enterBuiltInFullscreen()
        }
        viewModel.onRequestExitFullscreen = { [weak controller] in
            controller?.exitFullscreenIfNeeded()
        }

        viewModel.start()
        controller.showLauncherWindow()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            // Never intercept Cmd+Q, Cmd+F, Cmd+W, Cmd+Tab, or Ctrl shortcuts.
            let mods = event.modifierFlags.intersection([.command, .control])
            if !mods.isEmpty { return event }

            let handled = self.viewModel.handleKeyDown(
                keyCode: event.keyCode,
                characters: event.charactersIgnoringModifiers
            )
            return handled ? nil : event
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        viewModel.shutdown()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App Menu (PadBeats)
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu(title: "PadBeats")
        appMenu.addItem(
            withTitle: "Quit PadBeats",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        appMenuItem.submenu = appMenu

        // Window Menu
        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)
        let windowMenu = NSMenu(title: "Window")
        let fullScreenItem = NSMenuItem(
            title: "Toggle Fullscreen",
            action: #selector(NSWindow.toggleFullScreen(_:)),
            keyEquivalent: "f"
        )
        windowMenu.addItem(fullScreenItem)
        windowMenu.addItem(
            withTitle: "Close Window",
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        )
        windowMenuItem.submenu = windowMenu

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }
}

@main
enum PadBeatsMain {
    static func main() {
        if CommandLine.arguments.contains("--smoke-test") {
            let code = MainActor.assumeIsolated { GameViewModel.runSmokeTest() }
            Foundation.exit(code)
        }

        let app = NSApplication.shared
        let delegate = MainActor.assumeIsolated { AppDelegate() }
        app.delegate = delegate
        app.run()
    }
}
