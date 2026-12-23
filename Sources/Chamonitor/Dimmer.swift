import AppKit
import ColorSync
import MonitorCore

/// Darkens or warms the picture by changing the display's colour table. macOS undoes this by
/// itself when the app closes, even after a crash.
@MainActor
final class Dimmer {
    private struct Table { var red: [Float]; var green: [Float]; var blue: [Float] }

    private var target = PictureTone.neutral
    private var shown = PictureTone.neutral
    private var selector: String?
    private var originals: [CGDirectDisplayID: Table] = [:]
    private var fade: Task<Void, Never>?

    /// Returns false if no external monitor was found or macOS refused the change.
    func set(_ tone: PictureTone, selector: String?, animated: Bool) -> Bool {
        if selector != self.selector {
            restore()
            self.selector = selector
        }
        guard tone != target || shown != target else { return true }
        fade?.cancel()
        target = tone
        guard animated else { return show(tone) }

        let start = shown
        guard show(start.moved(toward: tone, progress: 0.05)) else { return false }
        fade = Task { @MainActor in
            for step in 2...20 {
                try? await Task.sleep(nanoseconds: 20_000_000)
                if Task.isCancelled { return }
                _ = self.show(start.moved(toward: tone, progress: Double(step) / 20))
            }
        }
        return true
    }

    /// macOS drops the changes after sleep or when a display is reconnected.
    func reapply() {
        fade?.cancel()
        let wanted = target
        restore()
        target = wanted
        if wanted != .neutral { _ = show(wanted) }
    }

    private func restore() {
        fade?.cancel()
        if !originals.isEmpty { CGDisplayRestoreColorSyncSettings() }
        originals = [:]
        shown = .neutral
        target = .neutral
    }

    private func show(_ tone: PictureTone) -> Bool {
        guard let id = Self.externalDisplay(matching: selector) else { return false }
        if originals[id] == nil { originals[id] = Self.readTable(id) }
        guard let original = originals[id] else { return false }
        let (r, g, b) = tone.multipliers
        let red = original.red.map { $0 * r }
        let green = original.green.map { $0 * g }
        let blue = original.blue.map { $0 * b }
        guard CGSetDisplayTransferByTable(id, UInt32(red.count), red, green, blue) == .success
        else { return false }
        shown = tone
        return true
    }

    private static func readTable(_ id: CGDirectDisplayID) -> Table? {
        let capacity = CGDisplayGammaTableCapacity(id)
        guard capacity > 0 else { return nil }
        var red = [Float](repeating: 0, count: Int(capacity))
        var green = red, blue = red
        var count: UInt32 = 0
        guard CGGetDisplayTransferByTable(id, capacity, &red, &green, &blue, &count) == .success,
              count > 0 else { return nil }
        let n = Int(count)
        return Table(red: Array(red.prefix(n)), green: Array(green.prefix(n)), blue: Array(blue.prefix(n)))
    }

    private static func externalDisplay(matching selector: String?) -> CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success else { return nil }
        let external = ids.prefix(Int(count)).filter { CGDisplayIsBuiltin($0) == 0 }
        guard let selector, UUID(uuidString: selector) != nil else { return external.first }
        return external.first { id in
            guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
                  let text = CFUUIDCreateString(nil, uuid) as String? else { return false }
            return text.caseInsensitiveCompare(selector) == .orderedSame
        }
    }
}
