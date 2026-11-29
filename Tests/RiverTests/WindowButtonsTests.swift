import AppKit
import SwiftUI
import Testing
@testable import River

/// The window buttons River draws, read back from a render: the Settings window's three, and
/// the setup wizard's, which cannot be closed (planning 0040).
@Suite("WindowButtons")
@MainActor
struct WindowButtonsTests {
    // Without this the wizard's change to the shared view could recolor or drop Settings' close
    // button, which planning 0040 (decision 5) says must not change.
    @Test("with a close action, close is akane and the other two are dimmed alike", arguments: [NSAppearance.Name.aqua, .darkAqua])
    func settingsButtons(_ appearance: NSAppearance.Name) throws {
        let buttons = try colors(of: WindowButtons {}, appearance: appearance)
        #expect(redness(buttons[0]) > 0.25)
        #expect(redness(buttons[1]) < 0.05)
        #expect(distance(buttons[1], buttons[2]) < 0.01)
    }

    // Without this the wizard would show a red close button that does nothing when clicked.
    @Test("with no close action, all three are dimmed as Settings' minimise and zoom are", arguments: [NSAppearance.Name.aqua, .darkAqua])
    func disabledClose(_ appearance: NSAppearance.Name) throws {
        let settings = try colors(of: WindowButtons {}, appearance: appearance)
        let wizard = try colors(of: WindowButtons(close: nil), appearance: appearance)
        for button in wizard { #expect(distance(button, settings[1]) < 0.01) }
    }

    // The color at the middle of each of the three circles, drawn on the window's tint as in a
    // key window.
    private func colors(of buttons: WindowButtons, appearance: NSAppearance.Name) throws -> [NSColor] {
        let step = Constants.windowButtonDiameter + Constants.windowButtonSpacing
        let size = CGSize(width: 2 * step + Constants.windowButtonDiameter, height: Constants.windowButtonDiameter)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        let host = NSHostingView(rootView: buttons.environment(\.controlActiveState, .key)
            .background(Color(nsColor: Palette.windowTint)))
        host.frame = NSRect(origin: .zero, size: size)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let scale = Double(rep.pixelsWide) / size.width
        return try (0..<3).map { index in
            let x = (Constants.windowButtonDiameter / 2 + Double(index) * step) * scale
            return try #require(rep.colorAt(x: Int(x), y: rep.pixelsHigh / 2))
        }
    }

    // How far red leads green and blue: akane is about 0.4 in either appearance, the dimmed ink
    // near 0. The render is in the display's color space, so an exact match would depend on the Mac.
    private func redness(_ color: NSColor) -> Double {
        guard let c = color.usingColorSpace(.sRGB) else { return 0 }
        return c.redComponent - max(c.greenComponent, c.blueComponent)
    }

    // The largest difference between two colors' red, green and blue, in sRGB.
    private func distance(_ first: NSColor, _ second: NSColor) -> Double {
        guard let a = first.usingColorSpace(.sRGB), let b = second.usingColorSpace(.sRGB) else { return 1 }
        return max(abs(a.redComponent - b.redComponent), abs(a.greenComponent - b.greenComponent), abs(a.blueComponent - b.blueComponent))
    }
}
