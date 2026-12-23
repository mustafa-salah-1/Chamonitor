import AppKit
import MonitorCore
import SwiftUI
import UniformTypeIdentifiers

struct EditorView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Form {
            GeneralSection()
            ForEach(model.config.profiles) { ProfileSection(profile: $0) }
            Section {
                Button("Save current settings as a profile") { model.saveCurrentAsProfile() }
            }
            AppsSection()
            ScheduleSection()
        }
        .formStyle(.grouped)
    }
}

private struct GeneralSection: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Section("General") {
            Picker("Monitor", selection: $model.config.display) {
                Text("Automatic").tag(String?.none)
                ForEach(model.displays) { Text($0.name).tag(String?.some($0.selector)) }
            }
            Toggle("Open at login", isOn: Binding(get: { model.opensAtLogin },
                                                  set: { model.setOpensAtLogin($0) }))
            Text("Shortcuts: \(HotKeys.modifierLabel)1 to 6 choose a profile, and \(HotKeys.modifierLabel)↑ and ↓ change brightness.")
                .font(.callout).foregroundStyle(.secondary)
            if let message = model.message {
                Text(message).font(.callout).foregroundStyle(.red)
            }
        }
    }
}

private struct ProfileSection: View {
    @EnvironmentObject var model: AppModel
    let profile: Profile

    private static let icons = [
        "display", "chevron.left.forwardslash.chevron.right", "film", "moon", "sun.max",
        "book", "gamecontroller", "paintbrush", "music.note", "video", "briefcase", "cup.and.saucer",
    ]

    // Looked up by id, not position, so deleting an item can't leave a control
    // pointing past the end of the list.
    private var edited: Binding<Profile> {
        Binding(
            get: { model.config.profiles.first { $0.id == profile.id } ?? profile },
            set: { new in
                if let i = model.config.profiles.firstIndex(where: { $0.id == profile.id }) {
                    model.config.profiles[i] = new
                }
            })
    }

    var body: some View {
        Section(profile.name) {
            TextField("Name", text: edited.name)
            Picker("Icon", selection: edited.icon) {
                ForEach(Self.icons, id: \.self) { Image(systemName: $0).tag($0) }
            }
            LevelRow(label: "Brightness", value: edited.brightness)
            WarmthRow(value: edited.warmth)
            LevelRow(label: "Contrast", value: edited.contrast)
            LevelRow(label: "Volume", value: edited.volume)
            Picker("Input", selection: edited.input) {
                Text("Don't change").tag(Int?.none)
                Text("HDMI 1").tag(Int?.some(17))
                Text("HDMI 2").tag(Int?.some(18))
                Text("DisplayPort 1").tag(Int?.some(15))
                Text("DisplayPort 2").tag(Int?.some(16))
                Text("USB-C").tag(Int?.some(27))
            }
            HStack {
                Button("Try it") { model.choose(profile) }
                Button { model.move(profile, by: -1) } label: { Image(systemName: "arrow.up") }
                    .disabled(model.config.profiles.first?.id == profile.id)
                    .accessibilityLabel("Move up")
                Button { model.move(profile, by: 1) } label: { Image(systemName: "arrow.down") }
                    .disabled(model.config.profiles.last?.id == profile.id)
                    .accessibilityLabel("Move down")
                Spacer()
                Button("Delete", role: .destructive) { model.delete(profile) }
            }
        }
    }
}

private struct AppsSection: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Section("Apps") {
            ForEach(model.config.appRules) { rule in
                HStack {
                    Picker(rule.name, selection: profileBinding(rule)) {
                        ForEach(model.config.profiles) { Text($0.name).tag($0.id) }
                    }
                    Button {
                        model.config.appRules.removeAll { $0.id == rule.id }
                    } label: { Image(systemName: "trash") }
                        .accessibilityLabel("Delete \(rule.name)")
                }
            }
            Button("Add app…") { addApp() }
                .disabled(model.config.profiles.isEmpty)
            Text("The profile is used while the app is in front, then your earlier settings come back. Volume and input don't change.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private func profileBinding(_ rule: AppRule) -> Binding<UUID> {
        Binding(
            get: { model.config.appRules.first { $0.id == rule.id }?.profileID ?? rule.profileID },
            set: { new in
                if let i = model.config.appRules.firstIndex(where: { $0.id == rule.id }) {
                    model.config.appRules[i].profileID = new
                }
            })
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.prompt = "Add"
        guard panel.runModal() == .OK, let url = panel.url,
              let bundleID = Bundle(url: url)?.bundleIdentifier,
              let first = model.config.profiles.first else { return }
        model.config.appRules.removeAll { $0.bundleID == bundleID }
        model.config.appRules.append(AppRule(bundleID: bundleID,
                                             name: url.deletingPathExtension().lastPathComponent,
                                             profileID: first.id))
    }
}

private struct ScheduleSection: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Section("Schedule") {
            Picker("City for sunrise and sunset", selection: $model.config.place) {
                Text("Not set").tag(Place?.none)
                ForEach(places, id: \.self) { Text($0.name).tag(Place?.some($0)) }
            }
            if let sun = model.sunToday {
                Text("Today: sunrise \(clock(sun.sunrise)), sunset \(clock(sun.sunset))")
                    .font(.callout).foregroundStyle(.secondary)
            }
            ForEach(model.config.rules) { ScheduleRow(rule: $0) }
            Button("Add time") {
                if let first = model.config.profiles.first {
                    model.config.rules.append(ScheduleRule(minute: 12 * 60, profileID: first.id))
                }
            }
            .disabled(model.config.profiles.isEmpty)
            Text("Turn on Follow schedule in the menu to use these. Scheduled changes never switch the input.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    /// Includes a place typed into the config file by hand.
    private var places: [Place] {
        guard let own = model.config.place, !Place.presets.contains(own) else { return Place.presets }
        return [own] + Place.presets
    }

    private func clock(_ minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60, minute % 60)
    }
}

private struct ScheduleRow: View {
    @EnvironmentObject var model: AppModel
    let rule: ScheduleRule

    private var edited: Binding<ScheduleRule> {
        Binding(
            get: { model.config.rules.first { $0.id == rule.id } ?? rule },
            set: { new in
                if let i = model.config.rules.firstIndex(where: { $0.id == rule.id }) {
                    model.config.rules[i] = new
                }
            })
    }

    private var time: Binding<Date> {
        Binding(
            get: {
                let minute = edited.wrappedValue.minute
                return Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60,
                                             second: 0, of: Date()) ?? Date()
            },
            set: { edited.wrappedValue.minute = Schedule.minuteOfDay($0) })
    }

    var body: some View {
        HStack {
            Picker("At", selection: edited.sun) {
                Text("Time").tag(SunEvent?.none)
                Text("Sunrise").tag(SunEvent?.some(.sunrise))
                Text("Sunset").tag(SunEvent?.some(.sunset))
            }
            if rule.sun == nil {
                DatePicker("Time", selection: time, displayedComponents: .hourAndMinute)
                    .labelsHidden()
            } else if model.config.place == nil {
                Text("Choose a city").foregroundStyle(.red)
            }
            Picker("Use", selection: edited.profileID) {
                ForEach(model.config.profiles) { Text($0.name).tag($0.id) }
            }
            Button {
                model.config.rules.removeAll { $0.id == rule.id }
            } label: { Image(systemName: "trash") }
                .accessibilityLabel("Delete time")
        }
    }
}

/// A slider with a switch. Off means the profile leaves this setting alone.
struct LevelRow: View {
    let label: String
    @Binding var value: Int?

    var body: some View {
        HStack {
            Toggle(label, isOn: Binding(get: { value != nil }, set: { value = $0 ? 50 : nil }))
                .toggleStyle(.checkbox)
                .frame(width: 110, alignment: .leading)
            Slider(value: Binding(get: { Double(value ?? 50) }, set: { value = Int($0) }), in: 0...100)
                .disabled(value == nil)
                .accessibilityLabel(label)
            Text(value.map(String.init) ?? "–").monospacedDigit().frame(width: 30, alignment: .trailing)
        }
    }
}

struct WarmthRow: View {
    @Binding var value: Int?

    var body: some View {
        HStack {
            Text("Warmth").frame(width: 110, alignment: .leading)
            Slider(value: Binding(get: { Double(value ?? 0) }, set: { value = Int($0) }), in: 0...100)
                .accessibilityLabel("Warmth")
            Text(value.map { $0 == 0 ? "Off" : String($0) } ?? "Off")
                .monospacedDigit().frame(width: 30, alignment: .trailing)
        }
    }
}
