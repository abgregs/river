import Foundation

/// What River's windows reach in the rest of the app: the Settings window and the setup
/// wizard both choose and delete models through the session, read the models on this Mac, and
/// record shortcuts through River's own hooks. `AppDelegate` builds it once, so both windows
/// reach the same things and the wiring lives in one place.
///
/// Every member is a closure, read when a window uses it, never when the value is built:
/// `AppDelegate` builds the transcription manager, which owns the models, from the onboarding
/// coordinator's saved progress, so the coordinator must not read the manager while it is built.
@MainActor
struct WindowReach {
    /// Chooses a model (`RiverSession.selectModel`).
    var selectModel: (String) -> Void
    /// Deletes a downloaded model (`RiverSession.deleteModel`).
    var deleteModel: (String) throws -> Void
    /// The models on this Mac (planning 0038).
    var modelStore: () -> ModelStore
    /// What a shortcut row's recorder reaches (planning 0036, The recorder).
    var shortcutHooks: (RiverShortcut) -> ShortcutRecorderHooks

    /// Reaches nothing: for tests and snapshots that build a window without the app.
    static let inert = WindowReach(
        selectModel: { _ in }, deleteModel: { _ in }, modelStore: { ModelStore() }, shortcutHooks: { _ in .inert }
    )
}
