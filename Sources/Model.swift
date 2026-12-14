import SwiftUI

final class Model: ObservableObject {
    @Published var settings = Settings.load() {
        didSet {
            guard settings != oldValue else { return }
            UserDefaults.standard.set(try? JSONEncoder().encode(settings), forKey: "settings")
            if oldValue.live != settings.live { clearFeedback(); refreshLevels() }
            recognizer = Recognizer()
            sync()
        }
    }
    @Published private(set) var connected = false
    @Published private(set) var protected = false
    @Published private(set) var levels: [Level: Double] = [:]
    @Published private(set) var feedback: String?
    @Published private(set) var icon = "hand.tap"
    @Published private(set) var activeZone: Zone?
    @Published private(set) var point: CGPoint?
    var visible = false
    var sleeping = false
    private var recognizer = Recognizer()
    private let pad = Trackpad()
    private let pointer = PointerGuard()
    private let hud = HUD()
    private var clearWork: DispatchWorkItem?
    private var lastUpdate = 0.0
    private var practice: [Level: Double] = [.brightness: 0.7, .volume: 0.45]
    private var playing = true
    private var track = 0
    private var switches: Set<Action> = []
    private var target: [Level: Double] = [:]

    init() {
        pad.onFrame = { [weak self] contacts, time in self?.frame(contacts, time: time) }
        refreshLevels()
    }

    func refreshLevels() {
        if settings.live {
            for level in Level.allCases { levels[level] = Controls.read(level) }
        } else {
            levels = practice
        }
    }

    func sync() {
        let listening = settings.enabled && !sleeping && (visible || settings.live)
        if listening {
            connected = pad.start()
        } else {
            pad.stop()
            connected = false
            recognizer = Recognizer()
            clearFeedback()
        }
        if connected && settings.protect && AXIsProcessTrusted() { pointer.start() } else { pointer.stop() }
        protected = pointer.available
        if !connected || recognizer.zone == nil {
            activeZone = nil
            point = nil
            pointer.update(armed: false)
            target.removeAll()
        }
    }

    private func frame(_ contacts: [Contact]?, time: Double) {
        guard connected else { return }
        guard let contacts, ProcessInfo.processInfo.systemUptime - time < 0.18 else {
            recognizer.reject()
            pointer.update(armed: false)
            activeZone = nil
            point = nil
            target.removeAll()
            return
        }
        let typing = (!contacts.isEmpty || recognizer.zone != nil) && CGEventSource.secondsSinceLastEventType(
            .combinedSessionState, eventType: .keyDown) < 0.35
        let dragging = !contacts.isEmpty && recognizer.zone == nil && NSEvent.pressedMouseButtons != 0
        let result = recognizer.process(contacts, time: time, settings: settings, inhibited: typing || dragging)
        pointer.update(armed: recognizer.zone != nil, tapped: result != nil && contacts.isEmpty)
        if activeZone != recognizer.zone { activeZone = recognizer.zone }
        if visible && (contacts.isEmpty || time - lastUpdate >= 1 / 60.0) {
            let position = contacts.count == 1 ? contacts.first.map { CGPoint(x: $0.x, y: 1 - $0.y) } : nil
            if point != position { point = position }
            lastUpdate = time
        }
        if let result { execute(result) }
        if recognizer.zone == nil { target.removeAll() }
    }

    func execute(_ command: Command) {
        guard settings.enabled else { return }
        switch command {
        case .adjust(let level, let delta):
            let current = target[level] ?? (settings.live ? Controls.read(level) : practice[level])
            guard let current else { report(level.rawValue + " unavailable", level.symbol); return }
            set(level, current + delta)
        case .set(let level, let value):
            set(level, value)
        case .perform(let action):
            if settings.live {
                Controls.perform(action) { [weak self] message in
                    guard let self, self.settings.live, self.settings.enabled else { return }
                    self.report(message, action.symbol)
                }
            } else {
                simulate(action)
            }
        }
    }

    private func set(_ level: Level, _ value: Double) {
        let result = min(1, max(level == .brightness && settings.live ? 0.03 : 0, value))
        if settings.live {
            guard Controls.write(level, result) else {
                report(level.rawValue + " unavailable", level.symbol)
                return
            }
        } else { practice[level] = result }
        if recognizer.zone != nil { target[level] = result }
        levels[level] = result
        report("\(level.rawValue) \(Int((result * 100).rounded()))%", level.symbol)
    }

    func simulate(_ action: Action) {
        let songs = ["Golden Hour", "Blue Current", "Afterglow"]
        switch action {
        case .playback:
            playing.toggle()
            report(playing ? "Playing · " + songs[track] : "Paused", playing ? "play.fill" : "pause.fill")
        case .next, .previous:
            track = (track + (action == .next ? 1 : 2)) % songs.count
            report(songs[track], action.symbol)
        case .microphone, .focus:
            let on = switches.insert(action).inserted
            if !on { switches.remove(action) }
            report(action == .microphone ? (on ? "Mic muted" : "Mic unmuted") :
                (on ? "Do Not Disturb on" : "Do Not Disturb off"), action.symbol)
        case .screenshot, .windows: report(action.rawValue, action.symbol)
        case .off: break
        }
    }

    func reset() {
        practice = [.brightness: 0.7, .volume: 0.45]
        playing = true
        track = 0
        switches = []
        settings = Settings()
        clearFeedback()
        refreshLevels()
    }

    private func clearFeedback() {
        clearWork?.cancel()
        feedback = nil
        hud.hide()
    }

    private func report(_ message: String, _ symbol: String) {
        clearWork?.cancel()
        feedback = message
        icon = symbol
        if settings.live && settings.showHUD { hud.show(message, symbol) }
        let work = DispatchWorkItem { [weak self] in
            self?.clearFeedback()
            self?.refreshLevels()
        }
        clearWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4, execute: work)
    }

    func requestAccess() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}

private final class HUD {
    private var panel: NSPanel?
    private let label = NSTextField(labelWithString: "")
    private let image = NSImageView()

    func show(_ text: String, _ symbol: String) {
        guard let screen = NSScreen.main else { return }
        if panel == nil {
            let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 316, height: 54),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.ignoresMouseEvents = true
            window.hidesOnDeactivate = false
            window.level = .statusBar
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            let view = NSVisualEffectView(frame: window.contentView!.bounds)
            view.material = .hudWindow
            view.state = .active
            view.wantsLayer = true
            view.layer?.cornerRadius = 18
            image.frame = NSRect(x: 17, y: 15, width: 24, height: 24)
            image.imageScaling = .scaleProportionallyUpOrDown
            label.frame = NSRect(x: 50, y: 16, width: 256, height: 21)
            label.font = .systemFont(ofSize: 15, weight: .medium)
            label.maximumNumberOfLines = 1
            label.lineBreakMode = .byTruncatingTail
            view.addSubview(image)
            view.addSubview(label)
            window.contentView = view
            panel = window
        }
        label.stringValue = text
        image.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        panel?.setFrameOrigin(NSPoint(x: screen.frame.midX - 158, y: screen.visibleFrame.minY + 66))
        panel?.orderFrontRegardless()
    }

    func hide() { panel?.orderOut(nil) }
}
