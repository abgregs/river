import SwiftUI

/// The wizard's second step (planning 0040, Steps; the look's Model): Settings' model table,
/// with the suggested model tagged, and a line under it that says what the chosen model is
/// doing. Select is Settings' own action, so the choice shows in both windows. The user goes on
/// once a model is chosen; the steps column keeps its progress in view (decision 9).
struct SetupModelStep: View {
    let model: SetupWizardModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ModelSectionView(appState: model.appState, store: model.modelStore, selectModel: model.selectModel,
                             deleteModel: { _ in }, suggested: Constants.defaultModel)
            Text(model.modelNote)
                .font(.system(size: 11))
                .foregroundStyle(SettingsInk(colorScheme).secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
    }
}
