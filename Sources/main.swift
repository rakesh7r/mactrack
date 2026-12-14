import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let model = Model()
    private var item: NSStatusItem!
    private var window: NSWindow!
    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?
    private var suspended = Set<String>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item = status
        let glyph = NSImage(size: NSSize(width: 23, height: 18), flipped: false) { _ in
            NSColor.black.set()
            let outline = NSBezierPath(roundedRect: NSRect(x: 1.5, y: 2, width: 20, height: 14),
                                       xRadius: 3.5, yRadius: 3.5)
            outline.lineWidth = 1.6
            outline.stroke()
            for x in [4.0, 17.0] {
                NSBezierPath(roundedRect: NSRect(x: x, y: 5, width: 2, height: 8), xRadius: 1, yRadius: 1).fill()
            }
            return true
        }
        glyph.isTemplate = true
        status.button?.image = glyph
        status.button?.setAccessibilityLabel("MacTrack")
        status.button?.toolTip = "MacTrack"
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        let host = NSHostingController(rootView: SettingsView(model: model))
        host.sizingOptions = [.preferredContentSize, .intrinsicContentSize]
        window = NSWindow(contentViewController: host)
        window.title = "MacTrack"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setContentSize(host.view.fittingSize)
        window.center()
        let center = NSWorkspace.shared.notificationCenter
        for (start, end, reason) in [
            (NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification, "sleep"),
            (NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification, "session"),
            (NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification, "screens")
        ] {
            for event in [start, end] {
                observers.append(center.addObserver(forName: event, object: nil, queue: .main) { [weak self] note in
                    guard let self else { return }
                    if note.name == start { self.suspended.insert(reason) }
                    else { self.suspended.remove(reason) }
                    self.model.sleeping = !self.suspended.isEmpty
                    self.model.sync()
                })
            }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            let model = self.model
            if model.settings.enabled && !model.sleeping && (model.visible || model.settings.live) {
                if !model.connected || (model.settings.protect && model.protected != AXIsProcessTrusted()) {
                    model.sync()
                }
                if model.visible && model.settings.live && model.activeZone == nil { model.refreshLevels() }
            }
            self.item.button?.appearsDisabled = !model.settings.enabled
        }
        show()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(withTitle: "Open MacTrack…", action: #selector(show), keyEquivalent: ",").target = self
        menu.addItem(withTitle: model.settings.enabled ? "Pause gestures" : "Resume gestures",
                     action: #selector(toggleEnabled), keyEquivalent: "").target = self
        menu.addItem(withTitle: model.settings.live ? "Switch to Practice" : "Enable Live gestures",
                     action: #selector(toggleMode), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit MacTrack", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc private func toggleEnabled() { model.settings.enabled.toggle() }
    @objc private func toggleMode() {
        model.settings.live.toggle()
        if !model.settings.live { show() }
    }
    @objc private func show() {
        model.visible = true
        model.sync()
        model.refreshLevels()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    func windowWillClose(_ notification: Notification) {
        model.visible = false
        model.sync()
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.sleeping = true
        model.sync()
        timer?.invalidate()
    }
}

if CommandLine.arguments.contains("--diagnose") {
    Controls.diagnostics()
    let pad = Trackpad()
    guard pad.start() else { print("Trackpad unavailable"); exit(1) }
    print("Built-in trackpad started")
    pad.stop()
    exit(0)
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
