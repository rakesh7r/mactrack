import Foundation

var passed = 0
func expect(_ condition: Bool, _ description: String) {
    guard condition else { fatalError("Failed: " + description) }
    passed += 1
}

func point(_ x: Double, _ y: Double, _ id: Int32 = 42) -> Contact {
    Contact(id: id, x: x, y: y)
}

var settings = Settings()
var recognizer = Recognizer()
@discardableResult
func frame(_ time: Double, _ contacts: Contact..., inhibited: Bool = false) -> Command? {
    recognizer.process(contacts, time: time, settings: settings, inhibited: inhibited)
}

func tap(_ time: Double, _ x: Double, _ y: Double) -> Command? {
    frame(time, point(x, y))
    return frame(time + 0.1)
}

expect(tap(1, 0.02, 0.93) == .perform(.playback), "top left")
expect(tap(2, 0.98, 0.93) == .perform(.playback), "top right")
expect(tap(3, 0.02, 0.07) == .perform(.previous), "previous")
expect(tap(4, 0.98, 0.07) == .perform(.next), "next")
expect(tap(4.15, 0.98, 0.07) == nil, "double activation guard")
expect(tap(5, 0.03, 0.6) == .adjust(.brightness, 0.05), "brightness step")
expect(tap(6, 0.99, 0.22) == .adjust(.volume, -0.05), "volume step")
expect(tap(7, 0.5, 0.93) == nil, "top middle")
frame(8, point(0.4, 0.5))
expect(frame(8.1, point(0.02, 0.8)) == nil && frame(8.2) == nil, "must start at edge")
frame(9, point(0.01, 0.4))
frame(9.03, point(0.01, 0.5), point(0.02, 0.6, 43))
expect(frame(9.07, point(0.01, 0.9)) == nil && frame(9.1) == nil, "two fingers cancel")
frame(10, point(0.02, 0.62))
expect(frame(10.05, point(0.02, 0.64)) == nil, "dead zone")
expect(frame(10.1, point(0.02, 0.87)) == .adjust(.brightness, 0.325), "swipe past corner")
expect(frame(10.2) == nil, "no tap after swipe")
frame(11, point(0.03, 0.94))
expect(frame(11.45) == nil, "long press")
frame(12, point(0.02, 0.94), inhibited: true)
expect(frame(12.1) == nil, "typing")
frame(13, point(0.03, 0.94))
frame(13.03, point(0.03, 0.85))
expect(frame(13.12) == nil, "corner drag")
frame(14, point(0.02, 0.5))
expect(frame(14.1, point(0.19, 0.7)) == nil && frame(14.15) == nil, "horizontal drift")
frame(15, point(0.94, 0.5))
expect(frame(15.1, point(0.95, 0.7, 123)) == nil && frame(15.18) == nil, "finger replacement")
settings.assignments = [.off, .focus, .screenshot, .microphone]
expect(tap(16, 0.03, 0.94) == nil, "disabled corner")
expect(tap(17, 0.98, 0.94) == .perform(.focus), "reassigned corner")
settings.width = 0.12
settings.taps = .position
expect(tap(18, 0.1, 0.5) == .set(.brightness, 0.5), "absolute tap")
settings.taps = .off
expect(tap(19, 0.95, 0.6) == nil, "tap disabled")
settings.sensitivity = 2
frame(20, point(0.96, 0.75))
expect(frame(20.08, point(0.96, 0.5)) == .adjust(.volume, -0.5), "swipe independent of tap mode")
expect(frame(20.11, point(0.96, 0.625)) == .adjust(.volume, 0.25), "relative reversal")
frame(20.2)
settings.enabled = false
expect(tap(21, 0.97, 0.9) == nil, "paused")
let reloaded = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
expect(reloaded == settings, "settings round trip")

var bytes = [UInt32](repeating: 0, count: 48)
for index in [0, 24] {
    bytes[index + 4] = UInt32(index + 7)
    bytes[index + 5] = index == 0 ? 3 : 4
    bytes[index + 8] = Float(0.125).bitPattern
    bytes[index + 9] = Float(0.75).bitPattern
}
func decode() -> [Contact]? { bytes.withUnsafeBytes { decodeFrame($0.baseAddress, count: 2) } }
let touches = decode()!
expect(touches.count == 2 && touches[1].id == 31 && touches[0].x == 0.125 && touches[1].y == 0.75, "raw contact layout")
bytes[5] = 5
bytes[29] = 6
expect(decode()?.isEmpty == true, "lift and linger")
bytes[29] = 10
expect(decode() == nil, "invalid touch state")
expect(decodeFrame(nil, count: 1) == nil && decodeFrame(nil, count: 0)?.isEmpty == true, "empty buffers")
print("Passed \(passed) checks")
