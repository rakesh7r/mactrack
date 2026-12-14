import Cocoa

func framework(_ name: String) -> UnsafeMutableRawPointer? {
    dlopen("/System/Library/PrivateFrameworks/\(name).framework/\(name)", RTLD_LAZY | RTLD_LOCAL)
}

func symbol<T>(_ library: UnsafeMutableRawPointer?, _ name: String, _ type: T.Type) -> T? {
    guard let library, let address = dlsym(library, name) else { return nil }
    return unsafeBitCast(address, to: type)
}

private typealias Device = UnsafeRawPointer
private typealias Callback = @convention(c) (Device, UnsafeRawPointer?, Int32, Double, Int32) -> Void

// MultitouchSupport supplies a temporary array of 96-byte records. Copy only active
// positions before returning to the driver. Never send its pointers to the UI.
func decodeFrame(_ buffer: UnsafeRawPointer?, count: Int32) -> [Contact]? {
    guard count >= 0, count <= 32, count == 0 || buffer != nil else { return nil }
    var contacts = [Contact]()
    for i in 0..<Int(count) {
        let record = buffer!.advanced(by: i * 96)
        let state = record.load(fromByteOffset: 20, as: Int32.self)
        guard (0...7).contains(state) else { return nil }
        if state == 3 || state == 4 {
            contacts.append(Contact(id: record.load(fromByteOffset: 16, as: Int32.self),
                                    x: Double(record.load(fromByteOffset: 32, as: Float.self)),
                                    y: Double(record.load(fromByteOffset: 36, as: Float.self))))
        }
    }
    return contacts
}

private let receive: Callback = { device, buffer, count, _, _ in
    let contacts = decodeFrame(buffer, count: count)
    let time = ProcessInfo.processInfo.systemUptime
    let identity = UInt(bitPattern: device)
    DispatchQueue.main.async {
        guard let active = Trackpad.active, let selected = active.device,
              UInt(bitPattern: selected) == identity, time >= active.started else { return }
        active.onFrame?(contacts, time)
    }
}

final class Trackpad {
    fileprivate static weak var active: Trackpad?
    fileprivate var device: Device?
    fileprivate var started = 0.0
    private var devices: CFArray?
    private static let library = framework("MultitouchSupport")
    private typealias Registration = @convention(c) (Device, Callback) -> Void
    private let unregister = symbol(library, "MTUnregisterContactFrameCallback", Registration.self)
    private let halt = symbol(library, "MTDeviceStop", (@convention(c) (Device) -> Int32).self)
    var onFrame: (([Contact]?, Double) -> Void)?

    func start() -> Bool {
        if device != nil { return true }
        guard let list = symbol(Self.library, "MTDeviceCreateList", (@convention(c) () -> Unmanaged<CFArray>?).self),
              let builtIn = symbol(Self.library, "MTDeviceIsBuiltIn", (@convention(c) (Device) -> Bool).self),
              let dimensions = symbol(Self.library, "MTDeviceGetSensorSurfaceDimensions",
                  (@convention(c) (Device, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32).self),
              let register = symbol(Self.library, "MTRegisterContactFrameCallback", Registration.self),
              let begin = symbol(Self.library, "MTDeviceStart", (@convention(c) (Device, Int32) -> Int32).self),
              let unregister, halt != nil, let list = list()?.takeRetainedValue() else { return false }
        for i in 0..<CFArrayGetCount(list) {
            guard let candidate = CFArrayGetValueAtIndex(list, i), builtIn(candidate) else { continue }
            var width: Int32 = 0, height: Int32 = 0
            guard dimensions(candidate, &width, &height) == 0, width > 6000, height > 3500 else { continue }
            register(candidate, receive)
            started = ProcessInfo.processInfo.systemUptime
            guard begin(candidate, 0) == 0 else {
                unregister(candidate, receive)
                continue
            }
            devices = list
            device = candidate
            Self.active = self
            return true
        }
        return false
    }

    func stop() {
        guard let device else { return }
        Self.active = nil
        unregister?(device, receive)
        _ = halt?(device)
        self.device = nil
        devices = nil
    }

    deinit { stop() }
}

// Filter only mouse events associated in time with an armed edge or corner.
// A short expiry lets normal pointing recover even if the driver drops a frame.
final class PointerGuard {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var until = 0.0
    private var droppedDown = false
    var available: Bool { tap != nil }

    func update(armed: Bool, tapped: Bool = false) {
        until = ProcessInfo.processInfo.systemUptime + (armed ? 0.09 : tapped ? 0.075 : 0)
    }

    func start() {
        guard tap == nil, AXIsProcessTrusted() else { return }
        let events: [CGEventType] = [.mouseMoved, .leftMouseDown, .leftMouseUp, .leftMouseDragged]
        let mask = events.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        let callback: CGEventTapCallBack = { _, type, event, context in
            let owner = Unmanaged<PointerGuard>.fromOpaque(context!).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = owner.tap { CGEvent.tapEnable(tap: tap, enable: true) }
            } else if owner.filter(type) { return nil }
            return Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
            options: .defaultTap, eventsOfInterest: mask, callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func filter(_ type: CGEventType) -> Bool {
        let armed = ProcessInfo.processInfo.systemUptime < until
        switch type {
        case .leftMouseDown: droppedDown = armed; return armed
        case .leftMouseUp:
            defer { droppedDown = false }
            return droppedDown
        case .leftMouseDragged: return droppedDown
        case .mouseMoved: return armed
        default: return false
        }
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        source = nil
        droppedDown = false
        until = 0
    }
    deinit { stop() }
}
