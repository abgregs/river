import SwiftUI

/// The wizard's left column (planning 0040, The look): 川 and "Set up River", then the four
/// steps, each a node and its name, with what was chosen under a done step's name, joined by a
/// thin line. It shows where setup stands and is not a way to move through it: the footer is.
struct SetupWizardSteps: View {
    let model: SetupWizardModel
    @AppStorage(Settings.dictationShortcut.name)
    private var dictationShortcut: Shortcut = Settings.dictationShortcut.defaultValue
    @AppStorage(Settings.activationMode.name)
    private var activationMode: ActivationMode = Settings.activationMode.defaultValue
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let ink = SettingsInk(colorScheme)
        let steps = model.steps(shortcut: dictationShortcut, mode: activationMode)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                KawaMarkShape()
                    .fill(ink.color)
                    .frame(width: 16, height: 16)
                    .accessibilityHidden(true)
                Text("Set up River")
                    .fontWeight(.semibold)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 18)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(steps) { step in
                    SetupStepRow(step: step, isLast: step.step == steps.last?.step,
                                 modelName: model.appState.modelSelection.inUse, fraction: model.appState.downloadFraction)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Setup steps")
            Spacer(minLength: 0)
        }
        .padding(.top, Constants.settingsTitleBarHeight + Constants.wizardFirstLineOffset)
        .padding(.horizontal, 14)
        .padding(.bottom, 16)
    }
}

private struct SetupStepRow: View {
    let step: SetupWizardPresentation.Step
    let isLast: Bool
    let modelName: String
    let fraction: Double?
    @Environment(\.colorScheme) private var colorScheme

    private static let padding: Double = 9
    private static let inset: Double = 8

    var body: some View {
        let ink = SettingsInk(colorScheme)
        // The name: full ink on screen, dimmed for a step not reached, in between otherwise.
        let name = step.isCurrent ? ink.color : ink.opacity(step.node == .upcoming ? 0.6 : 0.86)
        HStack(alignment: .top, spacing: 10) {
            SetupStepNode(step: step, modelName: modelName, fraction: fraction)
            VStack(alignment: .leading, spacing: 1) {
                Text(step.step.label)
                    .fontWeight(step.isCurrent ? .semibold : .regular)
                    .foregroundStyle(name)
                if let detail = step.detail {
                    Text(detail)
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(step.isFailure ? Color(nsColor: Palette.recording) : ink.secondary)
                }
            }
            .lineLimit(1)
            .padding(.top, 3)
            Spacer(minLength: 0)
        }
        .padding(.vertical, Self.padding)
        .padding(.horizontal, Self.inset)
        .frame(minHeight: Constants.wizardNodeDiameter + 2 * Self.padding, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ink.opacity(step.isCurrent ? 0.1 : 0)))
        // The line to the next node: from 2 pt under this node to 2 pt over the next, which sits
        // past this row's padding and the 2 pt between rows. Stronger once the step is done.
        .overlay(alignment: .topLeading) {
            if !isLast {
                Rectangle()
                    .fill(ink.opacity(step.isDone ? 0.5 : 0.16))
                    .frame(width: 1)
                    .padding(.top, Self.padding + Constants.wizardNodeDiameter + 2)
                    .padding(.bottom, -Self.padding)
                    .offset(x: Self.inset + Constants.wizardNodeDiameter / 2 - 0.5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(step.spoken)
        .accessibilityAddTraits(step.isCurrent ? .isSelected : [])
    }
}

/// A step's node: an outlined number, a stronger ring round it on screen, a filled circle with a
/// check once done, or a ring that fills, the permissions' with each grant and the model's with
/// its download.
private struct SetupStepNode: View {
    let step: SetupWizardPresentation.Step
    let modelName: String
    let fraction: Double?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let ink = SettingsInk(colorScheme)
        ZStack {
            switch step.node {
            case .upcoming:
                Circle().strokeBorder(ink.opacity(0.22), lineWidth: 1)
                number.fontWeight(.medium).foregroundStyle(ink.opacity(0.6))
            case .current:
                Circle().strokeBorder(ink.color, lineWidth: 1.5)
                number
            case .done:
                // The last step's check marks setup finishing, so it draws itself in on arrival.
                SetupDoneNode(animates: step.step == .tryIt)
            case .filling(let share):
                // The download's drawing at the share granted: the track, the arc and its head.
                SetupNodeRing(frame: StatusRingFrame(layers: [.init(opacity: 1, marks: StatusRing.download(share, breath: 0))], akane: 0))
                number
            case .model(let phase):
                SetupModelRing(model: modelName, phase: phase, fraction: fraction)
                // A failed ring draws its own exclamation mark where the number was.
                if phase != .failed { number }
            }
        }
        .frame(width: Constants.wizardNodeDiameter, height: Constants.wizardNodeDiameter)
        .accessibilityHidden(true)
    }

    private var number: Text {
        Text("\(step.step.number)").font(.system(size: 11, weight: .semibold).monospacedDigit())
    }
}

/// The status ring's drawing in a node (planning 0004): the 14 pt grid enlarged until the ring's
/// radius is the node's, so its stroke is 2 pt, drawn past the grid's own edge and inside the node.
private struct SetupNodeRing: View {
    let frame: StatusRingFrame
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        StatusRingGlyph(frame: frame, size: StatusRing.grid * Constants.wizardNodeRingRadius / Constants.statusRingRadius,
                        ink: Palette.HUD.for(colorScheme).text)
    }
}

/// The model's status ring in the Model step's node, moving as it does in Settings' Model
/// section: the arc glides with the download, the light turns while the model gets ready, and a
/// failure turns the ring akane round its exclamation mark. A load that starts again starts the
/// ring again.
private struct SetupModelRing: View {
    let model: String
    let phase: StatusRing.Phase
    let fraction: Double?
    @State private var cycle: StatusRingCycle?
    @State private var shownPhase: StatusRing.Phase?
    // A failed ring is still once its sign is drawn, so the timeline stops redrawing it.
    @State private var isStill = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: isStill)) { context in
            SetupNodeRing(frame: cycle.map { StatusRing.frame(at: $0.time(at: context.date), events: $0.events, reduceMotion: reduceMotion) }
                ?? StatusRing.frame(at: 0, events: StatusRingEvents(appearing: phase, fraction: fraction), reduceMotion: reduceMotion))
        }
        .onChange(of: phase, initial: true) { update() }
        .onChange(of: fraction) { update() }
        .task(id: phase) {
            isStill = false
            guard phase == .failed else { return }
            try? await Task.sleep(for: .seconds(Constants.statusRingSignDelaySeconds + Constants.statusRingSignSeconds))
            if !Task.isCancelled { isStill = true }
        }
    }

    // A phase that goes back (Try Again, or the model chosen again) is a new load.
    private func update() {
        let rank: [StatusRing.Phase: Int] = [.downloading: 0, .preparing: 1, .ready: 2, .failed: 2]
        let restarts = shownPhase.map { rank[phase, default: 0] < rank[$0, default: 0] } ?? false
        cycle = StatusRingCycle.next(restarts ? nil : cycle, phase: phase, model: model, fraction: fraction, at: Date())
        shownPhase = phase
    }
}

/// A done node's check, in an 11 pt box.
/// A done node: the filled circle with its check. The last step's comes in as setup finishes,
/// with the status ring's ready pace: the circle fills, then the check draws from its short
/// stroke to its long one. Under Reduce Motion it is there at once.
private struct SetupDoneNode: View {
    let animates: Bool
    @State private var isFilled: Bool
    @State private var drawn: Double
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(animates: Bool) {
        self.animates = animates
        _isFilled = State(initialValue: !animates)
        _drawn = State(initialValue: animates ? 0 : 1)
    }

    var body: some View {
        let ink = SettingsInk(colorScheme)
        ZStack {
            Circle().strokeBorder(ink.color, lineWidth: 1.5)
            Circle().fill(ink.color).opacity(isFilled ? 1 : 0)
            SetupStepCheck()
                .trim(from: 0, to: drawn)
                .stroke(Color(nsColor: Palette.windowTint), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                .frame(width: 11, height: 11)
        }
        .onAppear {
            guard animates, !isFilled else { return }
            if reduceMotion {
                isFilled = true
                drawn = 1
                return
            }
            withAnimation(.easeOut(duration: Constants.statusRingSettleSeconds)) { isFilled = true }
            withAnimation(.easeInOut(duration: Constants.statusRingCheckSeconds)
                .delay(Constants.statusRingSettleSeconds + Constants.statusRingCheckDelaySeconds)) { drawn = 1 }
        }
    }
}

private struct SetupStepCheck: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 11
        var path = Path()
        path.addLines([CGPoint(x: 2, y: 5.8), CGPoint(x: 4.4, y: 8.2), CGPoint(x: 9, y: 3)].map {
            CGPoint(x: rect.minX + $0.x * scale, y: rect.minY + $0.y * scale)
        })
        return path
    }
}
