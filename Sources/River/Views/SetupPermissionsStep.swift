import SwiftUI

/// The wizard's first step (planning 0040, The permissions step): Microphone and Accessibility,
/// each with what River uses it for and Grant, or Granted once it is; Input Monitoring only on
/// a Mac where macOS still needs it; then the note that says what happens next.
struct SetupPermissionsStep: View {
    let model: SetupWizardModel

    var body: some View {
        PermissionRows(grants: model.grants)
    }
}

/// The permission rows and the note under them, in the setup wizard and in Settings'
/// Permissions section: one way to ask for, explain and notice each permission. Settings, which
/// has no footer, offers Reopen River in the note when River couldn't reopen by itself.
struct PermissionRows: View {
    let grants: PermissionGrants
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let ink = SettingsInk(colorScheme)
        let permissions = grants.permissions
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(permissions.shownIndices.enumerated()), id: \.element) { position, index in
                SetupPermissionRow(permission: permissions.permissions[index], divider: position > 0) {
                    grants.grant(index)
                }
            }
            if let note = grants.note {
                HStack(spacing: 12) {
                    if permissions.needsReopen && !permissions.reopenFailed {
                        ProgressView().controlSize(.small)
                    }
                    Text(note)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if grants.place == .settings && permissions.needsReopen && permissions.reopenFailed {
                        Button("Reopen River", action: grants.reopenByHand)
                            .buttonStyle(RiverBezelButtonStyle())
                    }
                }
                .padding(.vertical, 11)
                .padding(.horizontal, 12)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ink.opacity(0.05)))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(ink.opacity(0.12), lineWidth: 0.5))
                .padding(.top, 14)
            }
        }
    }
}

private struct SetupPermissionRow: View {
    let permission: SetupPermissions.Permission
    let divider: Bool
    let grant: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let ink = SettingsInk(colorScheme)
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(permission.name)
                    .fontWeight(.medium)
                // The same line whatever the status: what River uses the permission for. A status
                // River couldn't read is never shown as granted; its row offers Grant.
                Text(permission.usage)
                    .font(.system(size: 11))
                    .foregroundStyle(ink.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if permission.status == .granted {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .medium))
                    Text("Granted")
                }
                .foregroundStyle(ink.opacity(0.86))
                .accessibilityElement(children: .combine)
            } else {
                Button("Grant", action: grant)
                    .buttonStyle(RiverBezelButtonStyle())
                    .accessibilityLabel("Grant \(permission.name)")
            }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .top) {
            if divider { Rectangle().fill(ink.opacity(0.08)).frame(height: 1) }
        }
    }
}
