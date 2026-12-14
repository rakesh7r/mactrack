import AppKit
import AudioToolbox

private enum Audio {
    static func address(_ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal)
                        -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func read<T: Numeric>(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress) -> T? {
        var property = address, size = UInt32(MemoryLayout<T>.size)
        var result: T = 0
        let status = withUnsafeMutablePointer(to: &result) {
            AudioObjectGetPropertyData(id, &property, 0, nil, &size, $0)
        }
        return status == noErr && size == MemoryLayout<T>.size ? result : nil
    }

    static func write<T: Numeric>(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress, _ value: T) -> Bool {
        var property = address
        return withUnsafePointer(to: value) {
            AudioObjectSetPropertyData(id, &property, 0, nil, UInt32(MemoryLayout<T>.size), $0) == noErr
        }
    }

    static var output: AudioObjectID? {
        read(AudioObjectID(kAudioObjectSystemObject), address(kAudioHardwarePropertyDefaultOutputDevice))
    }
    static var input: AudioObjectID? {
        read(AudioObjectID(kAudioObjectSystemObject), address(kAudioHardwarePropertyDefaultInputDevice))
    }
    static let volume = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput)
    static let speakerMute = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput)
    static let micMute = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeInput)
}

enum Controls {
    private static let display = framework("DisplayServices")
    private static let getLight = symbol(display, "DisplayServicesGetBrightness",
        (@convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32).self)
    private static let setLight = symbol(display, "DisplayServicesSetBrightness",
        (@convention(c) (UInt32, Float) -> Int32).self)
    private static let media = symbol(framework("MediaRemote"), "MRMediaRemoteSendCommand",
        (@convention(c) (Int32, CFDictionary?) -> Bool).self)

    private static var screen: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(ids.count), &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    static func read(_ level: Level) -> Double? {
        var value: Float = 0
        switch level {
        case .brightness:
            guard let screen, getLight?(screen, &value) == 0 else { return nil }
        case .volume:
            guard let device = Audio.output, let gain: Float = Audio.read(device, Audio.volume) else { return nil }
            let muted: UInt32? = Audio.read(device, Audio.speakerMute)
            value = muted == 1 ? 0 : gain
        }
        guard value.isFinite else { return nil }
        return min(1, max(0, Double(value)))
    }

    static func write(_ level: Level, _ target: Double) -> Bool {
        switch level {
        case .brightness:
            guard let screen else { return false }
            return setLight?(screen, Float(target)) == 0
        case .volume:
            guard let device = Audio.output, Audio.write(device, Audio.volume, Float(target)) else { return false }
            let muted: UInt32? = Audio.read(device, Audio.speakerMute)
            if muted == 1 && target > 0 { return Audio.write(device, Audio.speakerMute, UInt32(0)) }
            return true
        }
    }

    static var micMuted: Bool? {
        guard let device = Audio.input, let muted: UInt32 = Audio.read(device, Audio.micMute) else { return nil }
        return muted != 0
    }

    static func perform(_ action: Action, feedback: @escaping (String) -> Void) {
        switch action {
        case .playback, .next, .previous:
            let code: Int32 = action == .playback ? 2 : (action == .next ? 4 : 5)
            feedback(media?(code, nil) == true ? action.rawValue : "No media player responded")
        case .microphone:
            guard let input = Audio.input, let muted: UInt32 = Audio.read(input, Audio.micMute),
                  Audio.write(input, Audio.micMute, UInt32(muted == 0 ? 1 : 0)) else {
                feedback("This microphone can’t be muted")
                return
            }
            feedback(muted == 0 ? "Mic muted" : "Mic unmuted")
        case .windows:
            let url = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
            NSWorkspace.shared.openApplication(at: url, configuration: .init()) { _, error in
                DispatchQueue.main.async { feedback(error == nil ? action.rawValue : "Mission Control unavailable") }
            }
        case .screenshot:
            guard CGPreflightPostEventAccess(),
                  let down = CGEvent(keyboardEventSource: nil, virtualKey: 20, keyDown: true),
                  let up = CGEvent(keyboardEventSource: nil, virtualKey: 20, keyDown: false) else {
                feedback("Allow Accessibility for screenshots")
                return
            }
            for event in [down, up] {
                event.flags = [.maskCommand, .maskShift]
                event.post(tap: .cgSessionEventTap)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { feedback("Screenshot shortcut sent") }
        case .focus:
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            task.arguments = ["run", "MacTrack Focus"]
            task.standardOutput = FileHandle.nullDevice
            task.standardError = FileHandle.nullDevice
            task.terminationHandler = { process in
                DispatchQueue.main.async {
                    feedback(process.terminationStatus == 0 ? "Focus toggled" : "Check the MacTrack Focus shortcut")
                }
            }
            do { try task.run() } catch { feedback("Shortcuts unavailable") }
        case .off: break
        }
    }

    static func diagnostics() {
        for level in Level.allCases { print(level.rawValue, read(level) == nil ? "unavailable" : "read OK") }
        print("Display setter", setLight != nil, "Media commands", media != nil, "Mic mute control", micMuted != nil)
        print("Accessibility", AXIsProcessTrusted())
    }
}
