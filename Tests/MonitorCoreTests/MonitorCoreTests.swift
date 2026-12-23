import XCTest
@testable import MonitorCore

final class FakeRunner: CommandRunner, @unchecked Sendable {
    var calls: [String] = []
    var replies: [String: String] = [:]
    var failing: Set<String> = []
    var missing = false
    var failure = "no reply"

    func run(_ arguments: [String]) throws -> String {
        if missing { throw MonitorError.toolMissing }
        let line = arguments.joined(separator: " ")
        calls.append(line)
        if failing.contains(where: line.contains) { throw MonitorError.failed(failure) }
        return replies[line] ?? ""
    }
}

final class MonitorCoreTests: XCTestCase {
    let fake = FakeRunner()
    var controller: MonitorController { MonitorController(runner: fake, pause: 0) }

    func testApplySendsInputLast() throws {
        let p = Profile(name: "x", brightness: 60, contrast: 50, volume: 20, input: 17)
        XCTAssertEqual(try controller.apply(p, display: nil, includeInput: true), [])
        XCTAssertEqual(fake.calls, ["set luminance 60", "set contrast 50", "set volume 20", "set input 17"])
    }

    func testScheduleSkipsInputAndEmptyValues() throws {
        let p = Profile(name: "x", brightness: 60, input: 17)
        _ = try controller.apply(p, display: "2", includeInput: false)
        XCTAssertEqual(fake.calls, ["display 2 set luminance 60"])
    }

    func testOneFailureDoesNotStopTheRest() throws {
        fake.failing = ["contrast"]
        let p = Profile(name: "x", brightness: 60, contrast: 50, volume: 20)
        XCTAssertEqual(try controller.apply(p, display: nil, includeInput: true), [.contrast])
        XCTAssertEqual(fake.calls.count, 3)
    }

    func testMissingToolIsReported() {
        fake.missing = true
        XCTAssertThrowsError(try controller.apply(Profile(name: "x", brightness: 1), display: nil, includeInput: true)) {
            XCTAssertEqual($0 as? MonitorError, .toolMissing)
        }
    }

    func testLevelsAreClamped() throws {
        try controller.set(.luminance, to: 150, display: nil)
        try controller.set(.luminance, to: -5, display: nil)
        XCTAssertEqual(fake.calls, ["set luminance 100", "set luminance 0"])
    }

    func testGetParsesNumber() throws {
        fake.replies = ["get luminance": "42", "get volume": "oops"]
        XCTAssertEqual(try controller.get(.luminance, display: nil), 42)
        XCTAssertThrowsError(try controller.get(.volume, display: nil))
    }

    func testParseDisplays() {
        let id = "10ACB8A0-0000-0000-1419-0104A2435078"
        let found = MonitorController.parseDisplays("[1] AOC 24G2 (\(id))\n[2] Plain (HDMI)\nnoise")
        XCTAssertEqual(found, [Display(selector: id, name: "AOC 24G2"),
                               Display(selector: "2", name: "Plain (HDMI)")])
    }

    func testAutomaticSkipsBuiltInScreen() throws {
        let aoc = "34461731-4745-46DE-B88A-3CFEE5B0AFA1"
        let mac = "[1] (null) (\(Display.builtInUUID))"
        fake.replies = ["display list": "\(mac)\n[2] CQ27G4 (\(aoc))"]
        XCTAssertEqual(try controller.resolve(nil), aoc)
        XCTAssertEqual(try controller.resolve("2"), "2")
        fake.replies = ["display list": mac]
        XCTAssertThrowsError(try controller.resolve(nil)) {
            XCTAssertEqual($0 as? MonitorError, .noMonitor)
        }
    }

    func testProbe() throws {
        fake.replies = ["get luminance": "80"]
        XCTAssertEqual(try controller.probe(display: nil), .readable(brightness: 80))
        fake.failing = ["get"]
        fake.failure = "DDC communication failure: (iokit/?) unknown subsystem error"
        XCTAssertEqual(try controller.probe(display: nil), .unreachable)
        fake.failure = "no valid reply"
        XCTAssertEqual(try controller.probe(display: nil), .writeOnly)
        fake.missing = true
        XCTAssertThrowsError(try controller.probe(display: nil))
    }

    func testDimmingNeverGoesBlackOrBrighter() {
        XCTAssertEqual(PictureTone.neutral.multipliers.red, 1)
        XCTAssertEqual(PictureTone.neutral.multipliers.blue, 1)
        XCTAssertEqual(PictureTone(level: 500, warmth: -5), .neutral)
        XCTAssertEqual(PictureTone(level: -9, warmth: 0).multipliers.red, 0.15, accuracy: 0.001)
    }

    func testWarmthLowersBlueMost() {
        let warm = PictureTone(level: 100, warmth: 100).multipliers
        XCTAssertEqual(warm.red, 1)
        XCTAssertLessThan(warm.green, warm.red)
        XCTAssertLessThan(warm.blue, warm.green)
        XCTAssertGreaterThan(warm.blue, 0.3)
    }

    func testFadeEndsExactlyOnTarget() {
        let night = PictureTone(level: 15, warmth: 60)
        XCTAssertEqual(PictureTone.neutral.moved(toward: night, progress: 0), .neutral)
        XCTAssertEqual(PictureTone.neutral.moved(toward: night, progress: 1), night)
        XCTAssertEqual(PictureTone.neutral.moved(toward: night, progress: 0.5).warmth, 30)
    }

    func testProfilesSavedByOlderVersionsStillLoad() throws {
        let old = #"{"id":"10ACB8A0-0000-0000-1419-0104A2435078","name":"Mine","icon":"moon","brightness":15}"#
        let profile = try JSONDecoder().decode(Profile.self, from: Data(old.utf8))
        XCTAssertEqual(profile.brightness, 15)
        XCTAssertNil(profile.warmth)
    }

    private func sun(_ place: Place, _ zone: String, _ y: Int, _ m: Int, _ d: Int) -> SunTimes? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        let date = calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
        return SunTimes(on: date, at: place, calendar: calendar)
    }

    func testSunTimesMatchPublishedValues() throws {
        // London, 21 June: sunrise 04:43, sunset 21:21.
        let london = try XCTUnwrap(sun(Place("London", 51.51, -0.13), "Europe/London", 2026, 6, 21))
        XCTAssertEqual(Double(london.sunrise), 4 * 60 + 43, accuracy: 4)
        XCTAssertEqual(Double(london.sunset), 21 * 60 + 21, accuracy: 4)
        // New York, 21 December: sunrise 07:16, sunset 16:32.
        let ny = try XCTUnwrap(sun(Place("New York", 40.71, -74.01), "America/New_York", 2026, 12, 21))
        XCTAssertEqual(Double(ny.sunrise), 7 * 60 + 16, accuracy: 4)
        XCTAssertEqual(Double(ny.sunset), 16 * 60 + 32, accuracy: 4)
        XCTAssertNil(sun(Place("Tromso", 69.65, 18.96), "Europe/Oslo", 2026, 12, 21))
    }

    func testSunsetRuleNeedsAPlace() throws {
        let day = ScheduleRule(minute: 480, profileID: UUID())
        let evening = ScheduleRule(minute: 0, profileID: UUID(), sun: .sunset)
        let ny = try XCTUnwrap(sun(Place("New York", 40.71, -74.01), "America/New_York", 2026, 12, 21))
        XCTAssertEqual(Schedule.activeRule(in: [day, evening], at: 1100, sun: ny), evening)
        XCTAssertEqual(Schedule.activeRule(in: [day, evening], at: 700, sun: ny), day)
        XCTAssertEqual(Schedule.activeRule(in: [day, evening], at: 1100), day)
    }

    func testAppSwitching() {
        let movie = AppRule(bundleID: "vlc", name: "VLC", profileID: UUID())
        let code = AppRule(bundleID: "code", name: "Code", profileID: UUID())
        let rules = [movie, code]
        var s = AppSwitcher()
        XCTAssertEqual(s.activated("mail", rules: rules), .nothing)
        XCTAssertEqual(s.activated("vlc", rules: rules), .use(profileID: movie.profileID, remember: true))
        XCTAssertEqual(s.activated("vlc", rules: rules), .nothing)
        XCTAssertEqual(s.activated("code", rules: rules), .use(profileID: code.profileID, remember: false))
        XCTAssertEqual(s.activated("mail", rules: rules), .bringBack)
        XCTAssertEqual(s.activated("mail", rules: rules), .nothing)
        _ = s.activated("vlc", rules: rules)
        s.choseByHand()
        XCTAssertEqual(s.activated("mail", rules: rules), .nothing)
        XCTAssertEqual(s.activated("vlc", rules: rules), .use(profileID: movie.profileID, remember: true))
    }

    func testConfigFromOlderVersionStillLoads() throws {
        let old = #"{"profiles":[],"rules":[],"scheduleEnabled":true}"#
        let config = try JSONDecoder().decode(Config.self, from: Data(old.utf8))
        XCTAssertTrue(config.scheduleEnabled)
        XCTAssertEqual(config.appRules, [])
        XCTAssertNil(config.place)
        XCTAssertFalse(config.followLaptop)
    }

    func testFollowsLaptopOnlyWhenSomethingChanged() {
        var f = LaptopFollower()
        XCTAssertNil(f.next(nil, display: nil))
        XCTAssertEqual(f.next(0.5, display: nil), 50)
        XCTAssertNil(f.next(0.501, display: nil))
        XCTAssertNil(f.next(nil, display: nil))
        XCTAssertEqual(f.next(0.5, display: "2"), 50)
        XCTAssertEqual(f.next(1.2, display: "2"), 100)
        f.reset()
        XCTAssertEqual(f.next(1, display: "2"), 100)
        XCTAssertNil(f.next(.nan, display: "2"))
    }

    func testScheduleWrapsPastMidnight() {
        let day = ScheduleRule(minute: 480, profileID: UUID())
        let night = ScheduleRule(minute: 1260, profileID: UUID())
        let rules = [night, day]
        XCTAssertEqual(Schedule.activeRule(in: rules, at: 60), night)
        XCTAssertEqual(Schedule.activeRule(in: rules, at: 480), day)
        XCTAssertEqual(Schedule.activeRule(in: rules, at: 1300), night)
        XCTAssertNil(Schedule.activeRule(in: [], at: 60))
    }

    func testStoreRoundTripAndDamagedFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = ConfigStore(url: dir.appendingPathComponent("config.json"))
        XCTAssertEqual(try store.load().profiles.map(\.name), ["Coding", "Movie", "Night"])
        let config = Config.starter
        try store.save(config)
        XCTAssertEqual(try store.load(), config)
        try Data("broken".utf8).write(to: store.url)
        XCTAssertThrowsError(try store.load())
    }

    func testRealProcessRunner() throws {
        XCTAssertEqual(try M1DDCRunner(path: "/bin/echo").run(["hi"]), "hi")
        XCTAssertThrowsError(try M1DDCRunner(path: "/bin/false").run([]))
        XCTAssertThrowsError(try M1DDCRunner(path: "/nope").run([]))
    }
}
