import SwiftUI

/// The Settings window's three buttons, drawn by River in place of macOS's (maintainer,
/// 2026-11-28): set in from the window's corner, with close in akane and minimise and zoom
/// dimmed, since the window does neither. Like macOS's own, close turns as dim as the others
/// while the window is not the key window, and shows its cross while the pointer is over it.
/// A window that cannot be closed, the setup wizard (planning 0040), passes no `close` and gets
/// all three dimmed.
struct WindowButtons: View {
    let close: (() -> Void)?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.controlActiveState) private var activeState
    @State private var isHovered = false

    var body: some View {
        let ink = SettingsInk(colorScheme)
        let dimmed = ink.opacity(Constants.windowButtonDimmedOpacity)
        HStack(spacing: Constants.windowButtonSpacing) {
            if let close {
                Button(action: close) {
                    Circle()
                        .fill(activeState == .inactive && !isHovered ? dimmed : Color(nsColor: Palette.recording))
                        .overlay {
                            if isHovered {
                                Image(systemName: "xmark")
                                    .font(.system(size: 7, weight: .bold))
                                    .foregroundStyle(Color.black.opacity(0.55))
                            }
                        }
                        .frame(width: Constants.windowButtonDiameter, height: Constants.windowButtonDiameter)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .onHover { isHovered = $0 }
                .accessibilityLabel("Close")
            }
            ForEach(0..<(close == nil ? 3 : 2), id: \.self) { _ in
                Circle()
                    .fill(dimmed)
                    .frame(width: Constants.windowButtonDiameter, height: Constants.windowButtonDiameter)
                    .accessibilityHidden(true)
            }
        }
    }
}
