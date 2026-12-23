import AppKit
import Combine
import MonitorCore
import ServiceManagement

@MainActor
final class AppModel: ObservableObject {
    @Published var config: Config {
        didSet {
            if config != oldValue { save() }
            if config.followLaptop != oldValue.followLaptop { followLaptopChanged() }
        }
    }
    @Published var brightness: Double = 50
    @Published var contrast: Double = 50
    @Published var warmth: Double = 0
    @Published private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled
    @Published var activeProfileID: UUID?
    @Published var displays: [Display] = []
    @Published var message: String?
    /// True when the monitor ignores commands and the picture is darkened instead.
    @Published private(set) var isDimming = false
    /// While paused, the picture shows its true colours and nothing changes by itself.
    @Published private(set) var pausedUntil: Date?

    private let controller = MonitorController()
    private let dimmer = Dimmer()
    private var softLevel = 100
    private var hotKeys: HotKeys?
    private var switcher = AppSwitcher()
    private var frontApp: String?
    private var beforeApp: (settings: Profile, activeID: UUID?)?
    private var appChange: Task<Void, Never>?
    /// Settings read from or sent to the monitor, so they are safe to bring back.
    private var known: Set<Control> = []
    private let store: ConfigStore
    // One command at a time: the monitor can't handle overlapping requests.
    private let queue = DispatchQueue(label: "monitor-commands")
    private var timer: Timer?
    private var follower = LaptopFollower()
    private var followTimer: Timer?
    private var isSendingLaptopLevel = false
    private var lastRule: ScheduleRule?
    private var canSave = true
    private var screens: [String] = []
    private var observers: [NSObjectProtocol] = []

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        store = ConfigStore(url: base.appendingPathComponent("Chamonitor/config.json"))
        var loaded = Config.starter
        var problem: String?
        do {
            loaded = try store.load()
        } catch {
            problem = "Couldn't read your saved profiles, so changes won't be saved. "
                + "Fix or delete \(store.url.path), then reopen the app."
        }
        config = loaded
        message = problem
        canSave = problem == nil
        refresh()
        checkSchedule()
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        followLaptopChanged()
        hotKeys = HotKeys { [weak self] in self?.handle($0) }
        screens = Self.screenLayout()
        observers = [
            NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { [weak self] _ in Task { @MainActor in self?.screensChanged() } },
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
            ) { [weak self] _ in Task { @MainActor in self?.recheckSoon() } },
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
            ) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                let bundleID = app?.bundleIdentifier
                Task { @MainActor in self?.appActivated(bundleID) }
            },
        ]
    }

    private static func screenLayout() -> [String] {
        NSScreen.screens.map { "\($0.localizedName) \($0.frame)" }
    }

    private func screensChanged() {
        let layout = Self.screenLayout()
        guard layout != screens else { return }
        screens = layout
        recheckSoon()
    }

    /// Monitors need a moment after waking or reconnecting before they respond.
    private func recheckSoon() {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            self.dimmer.reapply()
            self.follower.reset()
            self.refresh()
        }
    }

    private func save() {
        guard canSave else { return }
        do { try store.save(config) } catch { message = error.localizedDescription }
    }

    /// Runs monitor work off the main thread, then handles the result on it.
    private func perform<T>(_ work: @escaping (MonitorController, String) throws -> T,
                            then finish: @escaping @MainActor (T) -> Void,
                            failed: (@MainActor (Error) -> Void)? = nil) {
        let controller = self.controller
        let choice = config.display
        queue.async {
            let result = Result { try work(controller, controller.resolve(choice)) }
            Task { @MainActor in
                switch result {
                case .success(let value): finish(value)
                case .failure(let error):
                    if let failed { failed(error) } else { self.message = error.localizedDescription }
                }
            }
        }
    }

    // MARK: Picture changes made by software

    private func updatePicture(animated: Bool) {
        let tone = pausedUntil != nil ? PictureTone.neutral
            : PictureTone(level: isDimming ? Double(softLevel) : 100, warmth: warmth)
        message = dimmer.set(tone, selector: config.display, animated: animated) ? nil
            : "Couldn't change the picture. Is the monitor connected?"
    }

    private func startDimming() {
        guard !isDimming else { return }
        isDimming = true
        follower.reset()
        brightness = Double(softLevel)
    }

    private func stopDimming() {
        guard isDimming else { return }
        isDimming = false
        follower.reset()
        softLevel = 100
        updatePicture(animated: true)
    }

    private func dim(to level: Int, animated: Bool = true) {
        startDimming()
        softLevel = level
        brightness = Double(level)
        updatePicture(animated: animated)
    }

    /// Works with every monitor, because it only changes the picture.
    func warmthChanged() {
        changedByHand()
        activeProfileID = nil
        updatePicture(animated: false)
    }

    /// Falls back to dimming unless there is simply no monitor.
    private func fallBack(after error: Error, to level: Int?) {
        if error as? MonitorError == .noMonitor {
            message = error.localizedDescription
        } else if let level {
            dim(to: level)
        } else {
            startDimming()
        }
    }

    // MARK: Pausing

    func pause(minutes: Double = 30) {
        pausedUntil = Date().addingTimeInterval(minutes * 60)
        updatePicture(animated: true)
    }

    func resume() {
        guard pausedUntil != nil else { return }
        pausedUntil = nil
        updatePicture(animated: true)
        checkSchedule()
        appActivated(frontApp)
    }

    private func tick() {
        if let end = pausedUntil, end <= Date() { resume() }
        checkSchedule()
    }

    // MARK: Following the laptop's screen

    private func followLaptopChanged() {
        followTimer?.invalidate()
        followTimer = nil
        guard config.followLaptop else { return }
        follower.reset()
        // macOS doesn't announce brightness changes, so look twice a second.
        followTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.followLaptop() }
        }
        followLaptop()
    }

    private func followLaptop() {
        guard config.followLaptop, pausedUntil == nil, !isSendingLaptopLevel,
              let level = follower.next(LaptopScreen.brightness(), display: config.display)
        else { return }
        if isDimming { dim(to: level); return }
        isSendingLaptopLevel = true
        perform({ try $0.set(.luminance, to: level, display: $1) }, then: {
            self.isSendingLaptopLevel = false
            self.brightness = Double(level)
            self.known.insert(.luminance)
        }, failed: {
            self.isSendingLaptopLevel = false
            self.fallBack(after: $0, to: level)
        })
    }

    // MARK: Following apps

    private func appActivated(_ bundleID: String?) {
        // Opening this app's own window isn't a change of activity.
        guard bundleID != Bundle.main.bundleIdentifier else { return }
        frontApp = bundleID
        appChange?.cancel()
        // Wait briefly, so passing through apps with Command-Tab changes nothing.
        appChange = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 500_000_000)
            if Task.isCancelled || self.pausedUntil != nil { return }
            self.followApp(bundleID)
        }
    }

    private func followApp(_ bundleID: String?) {
        switch switcher.activated(bundleID, rules: config.appRules) {
        case .nothing:
            break
        case .use(let profileID, let remember):
            if remember { beforeApp = (currentSettings(), activeProfileID) }
            guard var profile = config.profiles.first(where: { $0.id == profileID }) else { return }
            profile.volume = nil
            apply(profile, includeInput: false)
        case .bringBack:
            guard let (settings, activeID) = beforeApp else { return }
            beforeApp = nil
            apply(settings, includeInput: false, markActive: activeID)
        }
    }

    private func currentSettings() -> Profile {
        Profile(name: "Earlier settings",
                brightness: isDimming || known.contains(.luminance) ? Int(brightness) : nil,
                contrast: !isDimming && known.contains(.contrast) ? Int(contrast) : nil,
                warmth: Int(warmth))
    }

    /// Something was chosen by hand, so it stays after leaving an app and ends a pause.
    private func changedByHand() {
        switcher.choseByHand()
        beforeApp = nil
        pausedUntil = nil
    }

    // MARK: Actions

    func choose(_ profile: Profile) {
        changedByHand()
        apply(profile, includeInput: true)
    }

    var sunToday: SunTimes? {
        config.place.flatMap { SunTimes(on: Date(), at: $0) }
    }

    func move(_ profile: Profile, by offset: Int) {
        guard let from = config.profiles.firstIndex(where: { $0.id == profile.id }),
              config.profiles.indices.contains(from + offset) else { return }
        config.profiles.swapAt(from, from + offset)
    }

    /// Checks whether the monitor answers, and picks real control or dimming to match.
    func refresh() {
        perform({ c, display in
            (try c.displays(), try c.probe(display: display), try? c.get(.contrast, display: display))
        }, then: { found, reach, contrast in
            self.displays = found
            switch reach {
            case .readable(let value):
                self.stopDimming()
                self.brightness = Double(value)
                self.known.insert(.luminance)
                if let contrast { self.contrast = Double(contrast); self.known.insert(.contrast) }
            case .writeOnly:
                self.stopDimming()
            case .unreachable:
                self.startDimming()
            }
        }, failed: { self.fallBack(after: $0, to: nil) })
    }

    private func apply(_ profile: Profile, includeInput: Bool, markActive: UUID?? = nil) {
        let activeID = markActive ?? profile.id
        var profile = profile
        if config.followLaptop { profile.brightness = nil }
        warmth = Double(profile.warmth ?? 0)
        if isDimming {
            activeProfileID = activeID
            if let level = profile.brightness { softLevel = level; brightness = Double(level) }
            updatePicture(animated: true)
            return
        }
        updatePicture(animated: true)
        perform({ try $0.apply(profile, display: $1, includeInput: includeInput) }, then: { failed in
            self.activeProfileID = activeID
            if failed.contains(.luminance), let level = profile.brightness {
                self.dim(to: level)
                return
            }
            if let b = profile.brightness { self.brightness = Double(b); self.known.insert(.luminance) }
            if let c = profile.contrast, !failed.contains(.contrast) {
                self.contrast = Double(c)
                self.known.insert(.contrast)
            }
            self.message = failed.isEmpty ? nil
                : "The monitor didn't accept: " + failed.map(\.rawValue).joined(separator: ", ")
        }, failed: { error in
            self.activeProfileID = activeID
            self.fallBack(after: error, to: profile.brightness)
        })
    }

    func set(_ control: Control, to value: Double) {
        changedByHand()
        activeProfileID = nil
        // Otherwise the laptop would soon undo a brightness chosen by hand.
        if control == .luminance { config.followLaptop = false }
        let level = Int(value)
        if isDimming {
            if control == .luminance { dim(to: level, animated: false) }
            return
        }
        updatePicture(animated: false)
        perform({ try $0.set(control, to: level, display: $1) },
                then: { self.message = nil; self.known.insert(control) },
                failed: { error in
            if control == .luminance {
                self.fallBack(after: error, to: level)
            } else {
                self.message = error.localizedDescription
            }
        })
    }

    func saveCurrentAsProfile() {
        if isDimming {
            config.profiles.append(Profile(name: "New profile", brightness: Int(brightness),
                                           warmth: Int(warmth)))
            return
        }
        let warmth = Int(self.warmth)
        perform({ c, display in
            Profile(name: "New profile",
                    brightness: try c.get(.luminance, display: display),
                    contrast: try? c.get(.contrast, display: display),
                    volume: try? c.get(.volume, display: display),
                    warmth: warmth)
        }, then: { self.config.profiles.append($0) })
    }

    private func handle(_ action: HotKeys.Action) {
        switch action {
        case .profile(let index):
            if config.profiles.indices.contains(index) { choose(config.profiles[index]) }
        case .brighter: nudgeBrightness(by: 10)
        case .darker: nudgeBrightness(by: -10)
        }
    }

    private func nudgeBrightness(by amount: Double) {
        brightness = min(100, max(0, brightness + amount))
        set(.luminance, to: brightness)
    }

    func setOpensAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            message = "Couldn't change Open at login: \(error.localizedDescription)"
        }
        let status = SMAppService.mainApp.status
        opensAtLogin = status == .enabled
        if on, status == .requiresApproval {
            message = "Allow Chamonitor in System Settings > General > Login Items."
        }
    }

    func delete(_ profile: Profile) {
        config.rules.removeAll { $0.profileID == profile.id }
        config.appRules.removeAll { $0.profileID == profile.id }
        config.profiles.removeAll { $0.id == profile.id }
    }

    /// Applies a rule once when it starts, so a manual choice lasts until the next rule.
    /// Scheduled changes never switch input, which could blank the screen mid-work.
    func checkSchedule() {
        guard config.scheduleEnabled else { lastRule = nil; return }
        guard pausedUntil == nil else { return }
        let minute = Schedule.minuteOfDay(Date())
        guard let rule = Schedule.activeRule(in: config.rules, at: minute, sun: sunToday), rule != lastRule,
              let profile = config.profiles.first(where: { $0.id == rule.profileID })
        else { return }
        lastRule = rule
        if switcher.isHolding {
            // An app's profile is in use, so save this one for when the app is left.
            beforeApp = (profile, profile.id)
        } else {
            apply(profile, includeInput: false)
        }
    }
}
