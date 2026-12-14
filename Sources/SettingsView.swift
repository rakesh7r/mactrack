import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: Model

    private var status: String {
        if !model.settings.enabled { return "Gestures paused" }
        return model.connected ? "Built-in trackpad" : "Trackpad unavailable"
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text("MacTrack").font(.system(size: 22, weight: .bold))
                    HStack(spacing: 5) {
                        Circle().fill(model.connected ? .green : .secondary).frame(width: 7, height: 7)
                        Text(status).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Picker("Mode", selection: $model.settings.live) {
                    Text("Practice").tag(false)
                    Text("Live").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 156)
                Toggle("Enable gestures", isOn: $model.settings.enabled)
                    .toggleStyle(.switch).labelsHidden().help("Enable or pause gestures")
            }
            VStack(spacing: 11) {
                TrackpadView(model: model)
                Text(model.settings.live
                     ? "Live gestures control your Mac, even when this window is closed."
                     : "Try gestures on your trackpad. Practice leaves your Mac settings unchanged.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            VStack(spacing: 10) {
                HStack {
                    Text("Corner shortcuts").font(.headline)
                    Spacer()
                    Text("Tap once").foregroundStyle(.secondary).font(.caption)
                }
                Grid(horizontalSpacing: 22, verticalSpacing: 8) {
                    GridRow { shortcut(.topLeft); shortcut(.topRight) }
                    GridRow { shortcut(.bottomLeft); shortcut(.bottomRight) }
                }
                if model.settings.assignments.contains(.focus) {
                    Text("In Shortcuts, create “MacTrack Focus” with Set Focus → Toggle Do Not Disturb.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Divider().padding(.vertical, 2)
                HStack {
                    Text("Edge taps").font(.headline)
                    Spacer()
                    Picker("Tap behavior", selection: $model.settings.taps) {
                        ForEach(TapMode.allCases, id: \.self) { Text($0.rawValue) }
                    }.labelsHidden().pickerStyle(.segmented).frame(width: 352)
                }
                HStack(spacing: 24) {
                    adjustment("Edge width", $model.settings.width, 0.04...0.15, 0.01,
                               "\(Int((model.settings.width * 100).rounded()))%")
                    adjustment("Swipe sensitivity", $model.settings.sensitivity, 0.5...2.5, 0.1,
                               String(format: "%.1f×", model.settings.sensitivity))
                }
                Divider().padding(.vertical, 2)
                HStack {
                    Toggle("Block pointer movement and clicks", isOn: $model.settings.protect)
                    Spacer()
                    Toggle("Show on-screen feedback", isOn: $model.settings.showHUD)
                }
                if (model.settings.protect && model.connected && !model.protected) ||
                    (model.settings.assignments.contains(.screenshot) && !CGPreflightPostEventAccess()) {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Text(model.settings.protect && model.connected && !model.protected
                            ? "Without Accessibility, touches can also move the pointer or click."
                            : "Screenshots need Accessibility access.")
                            .font(.caption).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Allow Accessibility…") { model.requestAccess() }.controlSize(.small)
                    }.frame(minHeight: 28)
                }
            }
            .padding(16)
            .background(.background, in: RoundedRectangle(cornerRadius: 16))
            HStack {
                Button("Reset defaults") { model.reset() }
                Spacer()
                Button("Quit MacTrack") { NSApp.terminate(nil) }
                Button(model.settings.live ? "Run in menu bar" : "Close") { NSApp.keyWindow?.close() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 23).padding(.top, 4).padding(.bottom, 20)
        .frame(width: 604)
    }

    private func shortcut(_ corner: Corner) -> some View {
        HStack(spacing: 4) {
            Text(corner.name).font(.callout)
            Spacer(minLength: 0)
            Picker(corner.name, selection: $model.settings.assignments[corner.rawValue]) {
                ForEach(Action.allCases, id: \.self) { Text($0.rawValue) }
            }
            .labelsHidden().frame(width: 158)
        }
    }

    private func adjustment(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>,
                            _ step: Double, _ display: String) -> some View {
        VStack(spacing: 2) {
            HStack {
                Text(name)
                Spacer()
                Text(display).monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: value, in: range, step: step) { Text(name) }.labelsHidden()
        }.font(.callout)
    }
}

private struct TrackpadView: View {
    @ObservedObject var model: Model
    private let height: CGFloat = 214
    private let width: CGFloat = 350
    private var zoneWidth: CGFloat { max(29, model.settings.width * width) }
    private var zoneHeight: CGFloat { height * Settings.cornerHeight }
    private var edgeHeight: CGFloat { height - 2 * zoneHeight - 24 }

    var body: some View {
        HStack(spacing: 0) {
            readout(.brightness)
            ZStack {
                RoundedRectangle(cornerRadius: 20)
                    .fill(LinearGradient(colors: [Color(nsColor: .controlBackgroundColor),
                        Color(nsColor: .underPageBackgroundColor)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(.gray.opacity(0.45)))
                    .shadow(color: .black.opacity(0.14), radius: 6, y: 4)
                HStack {
                    column(.brightness, .topLeft, .bottomLeft)
                    Spacer()
                    column(.volume, .topRight, .bottomRight)
                }.padding(.horizontal, 7)
                VStack(spacing: 7) {
                    Image(systemName: model.feedback == nil ? "hand.draw" : model.icon)
                        .font(.system(size: 28, weight: .medium)).foregroundStyle(Color.indigo)
                    Text(model.feedback ?? (model.settings.enabled ? "Swipe either edge" : "Paused"))
                        .font(.headline).multilineTextAlignment(.center)
                    if model.feedback == nil && model.settings.enabled {
                        Text(model.settings.taps == .step ? "Tap high for +5%, low for −5%" :
                                model.settings.taps == .position ? "Tap to set a level" : "Tap a corner for shortcuts")
                            .foregroundStyle(.secondary).font(.caption)
                    }
                }.frame(width: 218).allowsHitTesting(false)
                if let point = model.point {
                    Circle().fill(.white.opacity(0.85)).overlay(Circle().stroke(.purple, lineWidth: 2))
                        .frame(width: 18, height: 18)
                        .position(x: point.x * width, y: point.y * height).allowsHitTesting(false)
                }
            }.frame(width: width, height: height)
            readout(.volume)
        }
    }

    private func readout(_ level: Level) -> some View {
        VStack(spacing: 4) {
            Image(systemName: level.symbol).font(.title2).foregroundStyle(level == .brightness ? .orange : .blue)
            Text(level.rawValue).font(.callout).foregroundStyle(.secondary)
            Text(model.levels[level].map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
                .font(.system(size: 24, weight: .semibold)).monospacedDigit()
        }.frame(maxWidth: .infinity)
    }

    private func column(_ level: Level, _ top: Corner, _ bottom: Corner) -> some View {
        let color: Color = level == .brightness ? .orange : .blue
        return VStack(spacing: 5) {
            corner(top)
            ZStack(alignment: .bottom) {
                color.opacity(0.14)
                color.opacity(0.76).frame(height: edgeHeight * (model.levels[level] ?? 0))
                VStack {
                    Image(systemName: "chevron.up")
                    Spacer()
                    Image(systemName: "chevron.down")
                }.font(.caption.bold()).foregroundStyle(.primary.opacity(0.65)).padding(.vertical, 9)
            }
            .frame(width: zoneWidth, height: edgeHeight)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(color, lineWidth: model.activeZone == .edge(level) ? 2 : 0.3))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { event in
                guard !model.settings.live else { return }
                model.execute(.set(level, 1 - event.location.y / edgeHeight))
            })
            corner(bottom)
        }
    }

    private func corner(_ corner: Corner) -> some View {
        let action = model.settings.assignments[corner.rawValue]
        let pressed = model.activeZone == .corner(corner)
        return Button {
            if !model.settings.live { model.execute(.perform(action)) }
        } label: {
            Image(systemName: action.symbol).font(.system(size: 14, weight: .semibold))
                .foregroundStyle(pressed ? .white : .indigo)
                .frame(width: zoneWidth, height: zoneHeight)
                .background(.indigo.opacity(pressed ? 1 : 0.13), in: RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain).allowsHitTesting(!model.settings.live && model.settings.enabled).help(corner.name + " · " + action.rawValue)
    }
}
