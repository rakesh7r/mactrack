import Foundation

enum Level: String, CaseIterable {
    case brightness = "Brightness", volume = "Volume"
    var symbol: String { self == .brightness ? "sun.max.fill" : "speaker.wave.2.fill" }
}

enum Action: String, Codable, CaseIterable {
    case playback = "Play / pause", previous = "Previous track", next = "Next track"
    case microphone = "Mute microphone", focus = "Do Not Disturb"
    case screenshot = "Screenshot", windows = "Mission Control", off = "Off"

    var symbol: String {
        switch self {
        case .playback: return "playpause.fill"
        case .previous: return "backward.end.fill"
        case .next: return "forward.end.fill"
        case .microphone: return "mic.slash.fill"
        case .focus: return "moon.fill"
        case .screenshot: return "camera.viewfinder"
        case .windows: return "rectangle.3.group"
        case .off: return "minus"
        }
    }
}

enum Corner: Int, CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight
    var name: String { ["Top left", "Top right", "Bottom left", "Bottom right"][rawValue] }
}

enum TapMode: String, Codable, CaseIterable {
    case step = "Step by 5%", position = "Set by position", off = "Off"
}

struct Settings: Codable, Equatable {
    var assignments: [Action] = [.playback, .playback, .previous, .next]
    var width = 0.08
    var sensitivity = 1.3
    var taps = TapMode.step
    var protect = true
    var showHUD = true
    var live = false
    var enabled = true
    static let cornerHeight = 0.145

    static func load() -> Self {
        guard let data = UserDefaults.standard.data(forKey: "settings"),
              let value = try? JSONDecoder().decode(Self.self, from: data),
              value.assignments.count == Corner.allCases.count,
              (0.04...0.15).contains(value.width), (0.5...2.5).contains(value.sensitivity)
        else { return Self() }
        return value
    }
}

struct Contact {
    let id: Int32
    // Normalized device coordinates, origin at the bottom left.
    let x: Double
    let y: Double
}

enum Zone: Equatable {
    case corner(Corner), edge(Level)

    init?(_ touch: Contact, settings: Settings) {
        let left = touch.x <= settings.width
        guard left || touch.x >= 1 - settings.width else { return nil }
        if touch.y > 1 - Settings.cornerHeight {
            self = .corner(left ? .topLeft : .topRight)
        } else if touch.y < Settings.cornerHeight {
            self = .corner(left ? .bottomLeft : .bottomRight)
        } else {
            self = .edge(left ? .brightness : .volume)
        }
    }
}

enum Command: Equatable {
    case adjust(Level, Double)
    case set(Level, Double)
    case perform(Action)
}

struct Recognizer {
    private struct Stroke {
        let start: Contact
        let zone: Zone
        let time: Double
        var lastY: Double
        var swiping = false
        var canTap = true
    }
    private var stroke: Stroke?
    private var blocked = false
    private var lastTap = -Double.infinity
    var zone: Zone? { stroke?.zone }

    // Once rejected, the whole contact sequence must lift before we can arm again.
    mutating func reject() {
        stroke = nil
        blocked = true
    }

    mutating func process(_ contacts: [Contact], time: Double, settings: Settings,
                          inhibited: Bool = false) -> Command? {
        guard settings.enabled, !inhibited else {
            reject()
            blocked = !contacts.isEmpty
            return nil
        }
        if contacts.isEmpty {
            defer { stroke = nil; blocked = false }
            guard let s = stroke, s.canTap, !s.swiping, time - s.time >= 0.025,
                  time - s.time <= 0.28, time - lastTap > 0.22 else { return nil }
            switch s.zone {
            case .corner(let corner):
                lastTap = time
                return .perform(settings.assignments[corner.rawValue])
            case .edge(let level):
                switch settings.taps {
                case .step: return .adjust(level, s.start.y >= 0.5 ? 0.05 : -0.05)
                case .position:
                    let margin = Settings.cornerHeight
                    return .set(level, (s.start.y - margin) / (1 - 2 * margin))
                case .off: return nil
                }
            }
        }
        guard !blocked, contacts.count == 1, let touch = contacts.first,
              (-0.02...1.02).contains(touch.x), (-0.02...1.02).contains(touch.y)
        else { reject(); return nil }
        guard var s = stroke else {
            guard let zone = Zone(touch, settings: settings) else { reject(); return nil }
            if case .corner(let corner) = zone, settings.assignments[corner.rawValue] == .off {
                reject()
                return nil
            }
            stroke = Stroke(start: touch, zone: zone, time: time, lastY: touch.y)
            return nil
        }
        let dx = abs(touch.x - s.start.x)
        let dy = abs(touch.y - s.start.y)
        guard touch.id == s.start.id, dx <= 0.065,
              min(touch.x, 1 - touch.x) <= settings.width + 0.03,
              s.swiping || time - s.time <= 0.48 else { reject(); return nil }
        if dx > 0.022 || dy > 0.033 { s.canTap = false }
        if case .corner = s.zone, !s.canTap || time - s.time > 0.28 {
            reject()
            return nil
        }
        defer { stroke = s }
        guard case .edge(let level) = s.zone else { return nil }
        if !s.swiping {
            guard dy >= 0.045, dy > dx * 1.6 else { return nil }
            s.swiping = true
        }
        let change = (touch.y - s.lastY) * settings.sensitivity
        guard abs(change) >= 0.01 else { return nil }
        s.lastY = touch.y
        return .adjust(level, change)
    }
}
