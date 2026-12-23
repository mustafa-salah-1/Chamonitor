import AppKit
import SwiftUI

/// Colours taken from the app icon.
enum Theme {
    static let lime = Color(red: 0.72, green: 0.98, blue: 0.43)
    static let leaf = Color(red: 0.16, green: 0.78, blue: 0.36)
    static let forest = Color(red: 0.10, green: 0.33, blue: 0.23)
    static let night = Color(red: 0.02, green: 0.10, blue: 0.07)

    static let skin = LinearGradient(colors: [lime, leaf], startPoint: .top, endPoint: .bottom)
    static let backdrop = LinearGradient(colors: [forest, night], startPoint: .top, endPoint: .bottom)

    /// Bright in dark mode, and a deeper green in light mode so it stays easy to see.
    static let accent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(red: 0.24, green: 0.82, blue: 0.41, alpha: 1)
            : NSColor(red: 0.07, green: 0.48, blue: 0.24, alpha: 1)
    })

    /// The curled tail. macOS colours it to suit the menu bar.
    static let menuIcon: NSImage = {
        let image = NSImage(named: "MenuIcon")
            ?? NSImage(systemSymbolName: "display", accessibilityDescription: nil)
            ?? NSImage()
        image.isTemplate = true
        return image
    }()
}

/// A profile in the menu bar panel. The one in use wears the chameleon's green.
struct ProfileButtonStyle: ButtonStyle {
    let isActive: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(isActive ? .semibold : .regular)
            .foregroundStyle(isActive ? Theme.night : Color.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background {
                let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
                if isActive {
                    shape.fill(Theme.skin)
                } else {
                    shape.fill(Color.white.opacity(0.10))
                }
            }
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
