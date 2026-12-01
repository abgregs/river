import AppKit
import SwiftUI

/// The setup wizard's opening (planning 0040's look, The opening): once, on the first open, the
/// window is one still field of its tint with 川 on it; one drop falls on the mark and its ring
/// widens slowly while the mark fades; the field is still for a moment; then the first step
/// fades in. The water is the recording indicator's, through `kawaOpening` in `KawaGlass.metal`.
/// Pure but for its views, so the rule and the pace are tested without a window.
enum SetupOpening {
    /// How the wizard's content appears when its window opens.
    enum Kind: Equatable {
        /// The opening, on the first open.
        case ripple
        /// A plain fade, for a launch that resumes setup.
        case fade
        /// At once: for tests and snapshots.
        case none
    }

    /// The first open is the wizard on Permissions with nothing saved and nothing granted yet.
    /// Anything else resumes setup, the reopen River does itself after a grant included, and
    /// fades in: the opening plays once.
    static func kind(step: OnboardingStep, progress: OnboardingProgress, anyPermissionGranted: Bool) -> Kind {
        step == .permissions && !progress.hasSavedProgress && !anyPermissionGranted ? .ripple : .fade
    }

    /// The opening's pace, in seconds from the window opening.
    struct Pace: Equatable {
        /// Whether a drop falls; under Reduce Motion, or with no shader, the mark only fades.
        let ripples: Bool
        let markIn: Double
        let markFade: ClosedRange<Double>
        /// When the first step starts to fade in, and over how long.
        let revealAt: Double
        let revealSeconds: Double
        let end: Double

        static let water = Pace(ripples: true, markIn: Constants.wizardOpeningMarkInSeconds,
                                markFade: Constants.wizardOpeningMarkFadeSeconds,
                                revealAt: Constants.wizardOpeningRevealAtSeconds,
                                revealSeconds: Constants.wizardOpeningRevealSeconds, end: Constants.wizardOpeningEndSeconds)
        static let still = Pace(ripples: false, markIn: Constants.wizardOpeningStillMarkInSeconds,
                                markFade: Constants.wizardOpeningStillMarkFadeSeconds,
                                revealAt: Constants.wizardOpeningStillRevealAtSeconds,
                                revealSeconds: Constants.wizardOpeningStillRevealSeconds,
                                end: Constants.wizardOpeningStillEndSeconds)

        static func `for`(reduceMotion: Bool, hasWater: Bool) -> Pace {
            reduceMotion || !hasWater ? still : water
        }

        /// How strongly the mark shows at `time`: it fades in, holds, and fades out.
        func markOpacity(at time: Double) -> Double {
            let fadeIn = ease(time / markIn)
            let fadeOut = ease((time - markFade.lowerBound) / (markFade.upperBound - markFade.lowerBound))
            return min(fadeIn, 1 - fadeOut)
        }

        private func ease(_ x: Double) -> Double {
            let t = min(max(x, 0), 1)
            return t * t * (3 - 2 * t)
        }
    }

    /// 川, centred in the window.
    static let markPath = Path(KawaMark.path(transform: KawaMark.transform(
        height: Constants.wizardOpeningMarkHeight,
        centredAt: CGPoint(x: Constants.wizardWindowSize.width / 2, y: Constants.wizardWindowSize.height / 2))))

    static let functionName = "kawaOpening"

    /// How far the shader samples from a pixel: the indicator's refraction, enlarged.
    static let maxSampleOffset = CGSize(width: 40, height: 40)

    /// The water for one frame at `time`.
    static func shader(_ library: ShaderLibrary, time: Double, colors: Palette.HUD) -> Shader {
        Shader(function: ShaderFunction(library: library, name: functionName),
               arguments: arguments(time: time, colors: colors).map(\.value.shaderArgument))
    }

    /// Every argument `kawaOpening` takes after the layer, named as `KawaGlass.metal` names its
    /// parameter and in its order, so a test holds the two together. The ripple's shape and the
    /// light are the indicator's own values; only the opening's drop, pace and scale are its own.
    static func arguments(time: Double, colors: Palette.HUD) -> [(name: String, value: GlassRenderer.Argument)] {
        typealias C = Constants
        let light = HUDSurface.lightDirection
        let size = C.kawaGlassRippleSize
        return [
            ("time", .float(time)), ("scale", .float(C.wizardOpeningScale)),
            ("drop", .float2(C.wizardWindowSize.width / 2, C.wizardWindowSize.height / 2)),
            ("dropTime", .float(C.wizardOpeningDropSeconds)), ("strength", .float(C.wizardOpeningDropStrength)),
            ("ringFrom", .float(C.wizardOpeningRingEndSeconds.lowerBound)),
            ("ringTo", .float(C.wizardOpeningRingEndSeconds.upperBound)),
            ("size", .float(size)), ("speed", .float(C.kawaGlassRippleSpeed * C.wizardOpeningSpeedFraction)),
            ("wavelength", .float(C.kawaGlassWavelength)), ("life", .float(C.wizardOpeningRingEndSeconds.upperBound)),
            ("spread", .float(C.kawaGlassRingSpread)), ("chirp", .float(C.kawaGlassRingChirp)),
            ("falloff", .float(C.kawaGlassRingFalloffRadius)), ("decay", .float(C.wizardOpeningDecaySeconds)),
            ("refract", .float(C.kawaGlassRefractionScale * C.kawaGlassRefraction)),
            ("spec", .float(C.kawaGlassHighlightScale * C.kawaGlassHighlights)),
            ("light", .float2(-light.dx, -light.dy)),
            ("shoulder", .float(C.kawaGlassShoulder)), ("glint", .float(C.kawaGlassGlint)),
            ("glintTightness", .float(C.kawaGlassGlintTightness)), ("gather", .float(C.kawaGlassGather)),
            ("under", .color(colors.tint)),
            ("litAmount", .float(colors.glassLitAmount)), ("shadeAmount", .float(colors.glassShadeAmount)),
            ("gatherLitAmount", .float(colors.glassGatherLitAmount)), ("gatherShadeAmount", .float(colors.glassGatherShadeAmount)),
        ]
    }
}

/// One frame of the opening at `time`: the field, the mark at its strength, and the water over
/// both when there is a shader and the pace has a drop.
struct SetupOpeningFrame: View {
    let time: Double
    let pace: SetupOpening.Pace
    let library: ShaderLibrary?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let colors = Palette.HUD.for(colorScheme)
        let size = Constants.wizardWindowSize
        let field = Canvas { context, _ in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(nsColor: colors.tint)))
            var mark = context
            mark.opacity = pace.markOpacity(at: time)
            mark.fill(SetupOpening.markPath, with: .color(Color(nsColor: colors.text)))
        }
        .frame(width: size.width, height: size.height)
        if let library, pace.ripples {
            field.layerEffect(SetupOpening.shader(library, time: time, colors: colors), maxSampleOffset: SetupOpening.maxSampleOffset)
        } else {
            field
        }
    }
}

/// The opening, running: its clock from when it appears, `reveal` when the first step should
/// fade in, and `end` when it is over. A click or any key ends it early.
struct SetupOpeningView: View {
    let reveal: (_ seconds: Double) -> Void
    let end: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var keyMonitor: Any?
    @State private var isOver = false

    var body: some View {
        let library = GlassRenderer.library
        let pace = SetupOpening.Pace.for(reduceMotion: reduceMotion, hasWater: library != nil)
        TimelineView(.animation(paused: isOver)) { context in
            SetupOpeningFrame(time: min(context.date.timeIntervalSince(start), pace.end), pace: pace, library: library)
        }
        .contentShape(Rectangle())
        .onTapGesture { finish(fadeSeconds: pace.revealSeconds) }
        .accessibilityHidden(true)
        .task {
            start = Date()
            try? await Task.sleep(for: .seconds(pace.revealAt))
            guard !Task.isCancelled, !isOver else { return }
            reveal(pace.revealSeconds)
            try? await Task.sleep(for: .seconds(pace.end - pace.revealAt))
            guard !Task.isCancelled, !isOver else { return }
            isOver = true
            end()
        }
        .onAppear {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { _ in
                finish(fadeSeconds: pace.revealSeconds)
                return nil
            }
        }
        .onDisappear {
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
        }
    }

    private func finish(fadeSeconds: Double) {
        guard !isOver else { return }
        isOver = true
        reveal(fadeSeconds)
        end()
    }
}
