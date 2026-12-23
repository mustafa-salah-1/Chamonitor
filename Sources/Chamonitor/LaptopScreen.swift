import CoreGraphics
import Foundation

/// Reads the brightness of the MacBook's own screen. macOS has no public call for this on
/// Apple silicon, so it uses a private one, and reports nothing if that ever goes away.
enum LaptopScreen {
    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32

    private static let getBrightness: GetBrightness? = {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        guard let library = dlopen(path, RTLD_LAZY),
              let symbol = dlsym(library, "DisplayServicesGetBrightness") else { return nil }
        return unsafeBitCast(symbol, to: GetBrightness.self)
    }()

    /// 0...1, or nil if the lid is closed, the screen is asleep or this Mac has no screen.
    static func brightness() -> Float? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard let getBrightness, CGGetOnlineDisplayList(16, &ids, &count) == .success,
              let id = ids.prefix(Int(count)).first(where: { CGDisplayIsBuiltin($0) != 0 }),
              CGDisplayIsAsleep(id) == 0 else { return nil }
        var value: Float = 0
        return getBrightness(id, &value) == 0 ? value : nil
    }
}
