import SwiftUI

/// A question or a notice River asks in one of its windows, as a sheet: an icon, a title, a line
/// and its buttons, all centred (maintainer, 2026-12-01). AppKit's alert can't centre its
/// contents and lays them out from the left, so River draws its own. Every such dialog uses this.
struct RiverAlert: Identifiable {
    struct Action {
        enum Role { case cancel, destructive, confirm }
        let title: String
        let role: Role
        var perform: () -> Void = {}
    }

    let id = UUID()
    /// An SF Symbol, drawn 44 pt in the label colour: what the dialog is about, never River's
    /// own icon, which beside "Delete" would read as deleting River.
    var symbol: String?
    let title: String
    let message: String
    /// Left to right. Cancel answers Escape; a destructive action takes no key, so Return never
    /// deletes; a lone confirm answers Return.
    let actions: [Action]
}

struct RiverAlertView: View {
    let alert: RiverAlert
    let dismiss: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let ink = SettingsInk(colorScheme)
        VStack(spacing: 0) {
            if let symbol = alert.symbol {
                Image(systemName: symbol)
                    .font(.system(size: 44, weight: .regular))
                    .foregroundStyle(Color(nsColor: .labelColor))
                    .accessibilityHidden(true)
                    .padding(.bottom, 16)
            }
            Text(alert.title)
                .font(.system(size: 13, weight: .semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(alert.message)
                .font(.system(size: 12))
                .foregroundStyle(ink.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            HStack(spacing: 10) {
                ForEach(Array(alert.actions.enumerated()), id: \.offset) { _, action in
                    button(action)
                }
            }
            .padding(.top, 20)
        }
        .frame(width: Self.width)
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 18)
    }

    static let width: Double = 232

    @ViewBuilder private func button(_ action: RiverAlert.Action) -> some View {
        let label = Text(action.title)
            .foregroundStyle(action.role == .destructive ? Color(nsColor: .systemRed) : Color(nsColor: .labelColor))
            .frame(maxWidth: .infinity)
        let base = Button {
            dismiss()
            action.perform()
        } label: { label }
            .buttonStyle(RiverBezelButtonStyle(height: 28))
        switch action.role {
        case .cancel: base.keyboardShortcut(.cancelAction)
        case .confirm where alert.actions.count == 1: base.keyboardShortcut(.defaultAction)
        default: base
        }
    }
}
