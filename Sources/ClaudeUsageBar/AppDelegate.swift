import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let model = AppModel()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private var clicksElsewhere: Any?
    private var settingsWindow: NSWindow?
    private var changes: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenu()

        statusItem.autosaveName = "ClaudeUsageBar"
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusItemClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        popover.behavior = .transient
        popover.delegate = self
        popover.contentViewController = NSHostingController(rootView: DetailsView(model: model) { [weak self] in
            self?.popover.performClose(nil)
            self?.showSettings()
        }).sizedToFit()

        // objectWillChange fires before the change, so draw on the next turn of the run loop.
        changes = model.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in self?.draw() }
        model.start()
        draw()
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.saveNow()
    }

    /// Opening the app again is the way in when macOS or another app hides the menu bar item.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    private func draw() {
        let renderer = MenuBarRenderer(model: model)
        statusItem.button?.image = renderer.image()
        statusItem.button?.setAccessibilityLabel("Claude usage: \(renderer.spokenText())")
    }

    @objc private func statusItemClicked() {
        guard let button = statusItem.button else { return }
        if NSApp.currentEvent?.type == .rightMouseUp {
            popover.performClose(nil)
            showMenu()
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            model.refreshIfOlder(than: 60)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            // macOS can leave another app active after this click, and then tooltips would not appear.
            popover.contentViewController?.view.window?.allowsToolTipsWhenApplicationIsInactive = true
            closePopoverOnClicksElsewhere()
            NSApp.activate()
        }
    }

    /// A transient popover only closes by itself while its app is active, and macOS can leave another app active.
    private func closePopoverOnClicksElsewhere() {
        stopWatchingClicks()
        clicksElsewhere = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                // The menu bar item closes the popover itself. Closing it here too would make that click open it again.
                if let item = self.statusItem.button?.window, item.frame.contains(NSEvent.mouseLocation) { return }
                self.popover.performClose(nil)
            }
        }
    }

    private func stopWatchingClicks() {
        clicksElsewhere.map(NSEvent.removeMonitor)
        clicksElsewhere = nil
    }

    func popoverDidClose(_ notification: Notification) {
        stopWatchingClicks()
    }

    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Refresh now", action: #selector(refresh), keyEquivalent: "r").target = self
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Claude Usage Bar", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        // Attached only for this click, so that a left click still opens the popover.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func refresh() {
        model.refresh()
    }

    @objc private func showSettings() {
        if settingsWindow == nil {
            settingsWindow = SettingsView.makeWindow(model: model)
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    /// Never visible, but it is what makes Cmd-C, Cmd-V, Cmd-W and Cmd-Q work in the settings window.
    private func makeMainMenu() -> NSMenu {
        let app = NSMenu()
        app.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")

        let main = NSMenu()
        for menu in [app, edit, window] {
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        return main
    }
}

private extension NSHostingController {
    func sizedToFit() -> Self {
        sizingOptions = .preferredContentSize
        return self
    }
}
