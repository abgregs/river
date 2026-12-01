import Foundation
import Testing
@testable import River

/// The wizard's opening (planning 0040's look, The opening): when it plays, its pace, and its
/// seam with `KawaGlass.metal`.
@Suite("SetupOpening")
struct SetupOpeningTests {
    // `kawaOpening`'s parameters after the position and the layer, as (type, name).
    static let parameters: [(type: String, name: String)] = {
        let signature = GlassRendererArgumentTests.source.components(separatedBy: "half4 kawaOpening(")[1]
            .components(separatedBy: ")")[0]
        return signature.components(separatedBy: ",").dropFirst(2).map { parameter in
            let words = parameter.split(whereSeparator: \.isWhitespace).map(String.init)
            return (words.dropLast().joined(separator: " "), words.last!)
        }
    }()

    // The seam between Swift and Metal is positional: a swapped pair of floats compiles and
    // renders, just wrong.
    @Test("every argument is the shader's parameter of the same name, kind and place")
    func matchesTheShaderSignature() {
        let expected = SetupOpening.arguments(time: 1, colors: .dark).map { name, value -> (type: String, name: String) in
            switch value {
            case .float: ("float", name)
            case .float2: ("float2", name)
            case .color: ("half4", name)
            case .floats: ("device const float *", name)
            }
        }
        #expect(Self.parameters.map(\.name) == expected.map(\.name))
        #expect(Self.parameters.map(\.type) == expected.map(\.type))
    }

    // Without this the opening would play again after the reopen River does itself after a
    // grant, or on every launch that resumes setup; it plays once (the look, The opening).
    @Test("the opening plays on the first open only; a resume fades in")
    func playsOnce() {
        #expect(SetupOpening.kind(step: .permissions, progress: OnboardingProgress(), anyPermissionGranted: false) == .ripple)
        // The automatic reopen after a grant: nothing saved yet, but permissions granted.
        #expect(SetupOpening.kind(step: .permissions, progress: OnboardingProgress(), anyPermissionGranted: true) == .fade)
        #expect(SetupOpening.kind(step: .permissions, progress: OnboardingProgress(chosenModel: "openai_whisper-small"),
                                  anyPermissionGranted: false) == .fade)
        #expect(SetupOpening.kind(step: .shortcut, progress: OnboardingProgress(completedSteps: ["permissions"]),
                                  anyPermissionGranted: true) == .fade)
    }

    // Without this the first step could fade in over the mark, or wait on an empty field after
    // the water, which read as a pause between two moments (maintainer, 2026-12-01): it comes in
    // once the mark has gone, while the ring's last fade finishes.
    @Test("the first step fades in once the mark has gone, before the ring has finished",
          arguments: [SetupOpening.Pace.water, .still])
    func revealFollowsTheMark(pace: SetupOpening.Pace) {
        #expect(pace.revealAt > pace.markFade.upperBound)
        #expect(pace.markOpacity(at: pace.revealAt) == 0)
        if pace.ripples {
            #expect(pace.revealAt <= Constants.wizardOpeningDropSeconds + Constants.wizardOpeningRingEndSeconds.upperBound)
        }
        #expect(pace.end >= pace.revealAt + pace.revealSeconds)
    }

    // Without this the mark could start or end at a jump, or the drop could land on a mark not
    // yet at full strength.
    @Test("the mark fades in, holds at full strength while the drop lands, and fades out")
    func markFades() {
        let pace = SetupOpening.Pace.water
        #expect(pace.markOpacity(at: 0) == 0)
        #expect(pace.markOpacity(at: Constants.wizardOpeningDropSeconds) == 1)
        #expect(pace.markOpacity(at: 2.4) > 0 && pace.markOpacity(at: 2.4) < 1)
        #expect(pace.markOpacity(at: pace.markFade.upperBound) == 0)
    }

    // Without this a Mac under Reduce Motion, or a bundle missing its shader, would get the drop.
    @Test("Reduce Motion, or no shader, keeps the mark still")
    func stillWithoutMotion() {
        #expect(SetupOpening.Pace.for(reduceMotion: false, hasWater: true) == .water)
        #expect(SetupOpening.Pace.for(reduceMotion: true, hasWater: true) == .still)
        #expect(SetupOpening.Pace.for(reduceMotion: false, hasWater: false) == .still)
        #expect(!SetupOpening.Pace.still.ripples)
    }
}
