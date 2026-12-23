import Foundation

public enum Control: String, CaseIterable, Sendable {
    case luminance, contrast, volume, input
}

public struct Display: Equatable, Identifiable, Sendable {
    public let selector: String
    public let name: String
    public var id: String { selector }

    /// macOS gives every MacBook's own screen this same UUID.
    static let builtInUUID = "37D8832A-2D66-02CA-B9F7-8F30A301B230"
    var isBuiltIn: Bool { selector.uppercased() == Self.builtInUUID }
}

public enum MonitorError: LocalizedError, Equatable {
    case toolMissing
    case noMonitor
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .toolMissing:
            return "m1ddc isn't installed. In Terminal, run: brew install m1ddc"
        case .noMonitor:
            return "No external monitor found. Check the cable."
        case .failed(let detail):
            return detail
        }
    }
}

/// How well a monitor responds to commands.
public enum Reach: Equatable, Sendable {
    case readable(brightness: Int)
    /// Takes commands but never answers, which some monitors do.
    case writeOnly
    /// Commands don't get through, often because of a hub or because DDC/CI is off.
    case unreachable
}

public protocol CommandRunner: Sendable {
    /// Runs the tool and returns what it printed. Throws if it fails.
    func run(_ arguments: [String]) throws -> String
}

/// Runs the m1ddc command-line tool.
public struct M1DDCRunner: CommandRunner {
    let path: String?

    public static let searchPaths = [
        "/opt/homebrew/bin/m1ddc", "/usr/local/bin/m1ddc",
        NSHomeDirectory() + "/.homebrew/bin/m1ddc",
    ]

    public init(path: String? = nil) {
        self.path = path
    }

    public func run(_ arguments: [String]) throws -> String {
        let candidates = path.map { [$0] } ?? Self.searchPaths
        guard let tool = candidates.first(where: FileManager.default.isExecutableFile(atPath:)) else {
            throw MonitorError.toolMissing
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let text = String(decoding: data, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard process.terminationStatus == 0 else {
            throw MonitorError.failed(text.isEmpty ? "The monitor didn't respond." : text)
        }
        return text
    }
}

public struct MonitorController: Sendable {
    let runner: CommandRunner
    let pause: TimeInterval

    /// `pause` is the gap between commands. Some monitors drop commands sent back to back.
    public init(runner: CommandRunner = M1DDCRunner(), pause: TimeInterval = 0.08) {
        self.runner = runner
        self.pause = pause
    }

    private func arguments(_ display: String?, _ command: [String]) -> [String] {
        (display.map { ["display", $0] } ?? []) + command
    }

    public func set(_ control: Control, to value: Int, display: String?) throws {
        let safe = control == .input ? value : min(100, max(0, value))
        _ = try runner.run(arguments(display, ["set", control.rawValue, String(safe)]))
    }

    public func get(_ control: Control, display: String?) throws -> Int {
        let text = try runner.run(arguments(display, ["get", control.rawValue]))
        guard let value = Int(text) else {
            throw MonitorError.failed("Unexpected reply from the monitor: \(text)")
        }
        return value
    }

    public func probe(display: String?) throws -> Reach {
        do {
            return .readable(brightness: try get(.luminance, display: display))
        } catch MonitorError.failed(let detail) {
            return detail.contains("no valid reply") ? .writeOnly : .unreachable
        }
    }

    /// Applies a profile and returns the controls that failed. One unsupported control
    /// (often volume) doesn't stop the rest. Input goes last, because after it
    /// changes the monitor may stop listening to this Mac.
    public func apply(_ profile: Profile, display: String?, includeInput: Bool) throws -> [Control] {
        var steps: [(Control, Int?)] = [(.luminance, profile.brightness),
                                        (.contrast, profile.contrast),
                                        (.volume, profile.volume)]
        if includeInput { steps.append((.input, profile.input)) }
        var failed: [Control] = []
        for (control, value) in steps {
            guard let value else { continue }
            do {
                try set(control, to: value, display: display)
            } catch MonitorError.toolMissing {
                throw MonitorError.toolMissing
            } catch {
                failed.append(control)
            }
            if pause > 0 { Thread.sleep(forTimeInterval: pause) }
        }
        return failed
    }

    /// External monitors only. The MacBook's own screen doesn't use these commands.
    public func displays() throws -> [Display] {
        Self.parseDisplays(try runner.run(["display", "list"])).filter { !$0.isBuiltIn }
    }

    /// The chosen monitor, or the first external one if none was chosen.
    public func resolve(_ choice: String?) throws -> String {
        if let choice { return choice }
        guard let first = try displays().first else { throw MonitorError.noMonitor }
        return first.selector
    }

    /// Reads lines such as "[1] AOC 24G2 (UUID)". The UUID is preferred as the
    /// selector, because list numbers can change when monitors are reconnected.
    static func parseDisplays(_ text: String) -> [Display] {
        text.split(separator: "\n").compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("["), let close = line.firstIndex(of: "]"),
                  let number = Int(line[line.index(after: line.startIndex)..<close])
            else { return nil }
            var name = line[line.index(after: close)...].trimmingCharacters(in: .whitespaces)
            var selector = String(number)
            if name.hasSuffix(")"), let open = name.lastIndex(of: "(") {
                let inner = String(name[name.index(after: open)...].dropLast())
                if UUID(uuidString: inner) != nil {
                    selector = inner
                    name = name[..<open].trimmingCharacters(in: .whitespaces)
                }
            }
            return Display(selector: selector, name: name.isEmpty ? "Display \(number)" : name)
        }
    }
}
