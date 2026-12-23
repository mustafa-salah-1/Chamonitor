import AppKit
import MonitorCore
import SwiftUI

@main
struct ChamonitorApp: App {
    @StateObject private var model = AppModel()

    init() {
        // Menu bar only, with no Dock icon.
        DispatchQueue.main.async { NSApp.setActivationPolicy(.accessory) }
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView().environmentObject(model)
        } label: {
            Image(nsImage: Theme.menuIcon).accessibilityLabel("Chamonitor")
        }
        .menuBarExtraStyle(.window)

        Window("Chamonitor", id: "editor") {
            EditorView().environmentObject(model).tint(Theme.accent)
        }
        .defaultSize(width: 560, height: 560)
    }
}

struct PanelView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 30, height: 30)
                    .accessibilityHidden(true)
                Text("Chamonitor").font(.headline)
            }
            ForEach(Array(model.config.profiles.enumerated()), id: \.element.id) { index, profile in
                Button { model.choose(profile) } label: {
                    HStack {
                        Label(profile.name, systemImage: profile.icon)
                        Spacer()
                        if model.activeProfileID == profile.id { Image(systemName: "checkmark") }
                        if index < HotKeys.profileKeys.count {
                            Text("\(HotKeys.modifierLabel)\(index + 1)").opacity(0.7)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(ProfileButtonStyle(isActive: model.activeProfileID == profile.id))
                .accessibilityAddTraits(model.activeProfileID == profile.id ? .isSelected : [])
            }
            Divider()
            LevelSlider(label: "Brightness", icon: "sun.max", value: $model.brightness,
                        live: model.isDimming) {
                model.set(.luminance, to: model.brightness)
            }
            LevelSlider(label: "Contrast", icon: "circle.lefthalf.filled", value: $model.contrast) {
                model.set(.contrast, to: model.contrast)
            }
            .disabled(model.isDimming)
            LevelSlider(label: "Warmth", icon: "thermometer.sun", value: $model.warmth, live: true) {
                model.warmthChanged()
            }
            if model.isDimming {
                Text("Software dimming. This monitor isn't accepting commands, so contrast, volume and input don't work. A hub is often the cause.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Toggle("Match laptop brightness", isOn: $model.config.followLaptop)
                .help("Profiles then leave brightness alone. Moving the brightness slider turns this off.")
            Toggle("Follow schedule", isOn: $model.config.scheduleEnabled)
                .onChange(of: model.config.scheduleEnabled) { _ in model.checkSchedule() }
            if let end = model.pausedUntil {
                HStack {
                    Text("Paused until \(end.formatted(date: .omitted, time: .shortened))")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Resume") { model.resume() }
                }
            } else {
                Button("Pause for 30 minutes") { model.pause() }
                    .help("Shows true colors and stops automatic changes")
            }
            if let message = model.message {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.yellow)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Button("Edit profiles…") {
                    openWindow(id: "editor")
                    NSApp.activate(ignoringOtherApps: true)
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 290)
        .tint(Theme.leaf)
        .background(Theme.backdrop)
        .environment(\.colorScheme, .dark)
        .onAppear { model.refresh() }
    }
}

/// Sends the value when the drag ends, so the monitor isn't flooded with commands.
/// Software dimming has no such limit, so `live` sends every change.
struct LevelSlider: View {
    let label: String
    let icon: String
    @Binding var value: Double
    var live = false
    let commit: () -> Void

    var body: some View {
        HStack {
            Image(systemName: icon).frame(width: 20)
            Slider(value: Binding(get: { value }, set: { value = $0; if live { commit() } }),
                   in: 0...100) { editing in if !editing { commit() } }
                .accessibilityLabel(label)
            Text("\(Int(value))").monospacedDigit().frame(width: 30, alignment: .trailing)
        }
        .help(label)
    }
}
