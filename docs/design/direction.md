# Design direction: River

The identity brief for the design phase that follows the naming decision ([../planning/0027_project-naming.md](../planning/0027_project-naming.md)). It fixes the *direction* — what the app should feel like and why — so that the icon, motion, sound, and page work that follows makes decisions against the same idea. It is not a spec; each surface below gets its own numbered planning item when it is picked up.

## The idea

**Text flows in and follows you.** You speak; words arrive at the cursor in whatever app you are in. The name is the metaphor: a river is continuous, goes wherever the ground goes, and is calm at the surface while moving underneath. The 0025 streaming-dictation direction (continuous insertion instead of paste-at-the-end) makes this literal later; the identity should anticipate it now.

**How it should feel:** sharp, snappy, responsive. Motion is *subtle yet striking* — fluid, never bouncy — and appears only where it carries meaning. The app is a utility that lives in the menu bar; it should be invisible until you call it and unmistakable while it is working.

## Principles

1. **Motion is state, never decoration.** Every animation maps to a transition on the cycle state seam ([../architecture/app-state-and-menu-bar.md](../architecture/app-state-and-menu-bar.md)): `.idle → .recording → .processing → .idle`, plus `.loading` and errors. If a transition has no motion, that is a decision; if a motion has no transition, it goes.
2. **Never steal focus.** The HUD is a non-activating panel that must not become key ([../planning/0002_recording-indicator-hud.md](../planning/0002_recording-indicator-hud.md)). No surface may pull the caret away from where the text is about to land. Identity work lives inside that constraint, not around it.
3. **Fluid, not bouncy.** Continuous easing curves and crossfades over springs and overshoot. The water vocabulary is *current, ripple, flow* — restrained, low amplitude, short. A recording is not a splash.
4. **Platform first.** SF Symbols and system materials by default; light and dark appearance; Reduce Motion honored (motion degrades to a crossfade, never to nothing); no custom fonts. Custom assets earn their place per surface, below.
5. **Quiet by default.** No sound unless opted in (the 0016 toggle), no persistent panels, no nagging. The HUD fades out on `.idle`; errors are transient statuses, not pinned warnings (0018). Cutting an animation is always an acceptable outcome of a review.

## Surfaces

| Surface | Today | Direction |
|---|---|---|
| **App icon** | **Shipped 2026-09-17** ([0028](../planning/0028_identity-implementation.md)): `River.icns`, the five-slat mark in ink on a charcoal squircle. **Redrawn 2026-09-24** ([0029](../planning/0029_pixel-identity.md)): the pixel r. **Redrawn 2026-10-15**: the stones r in ink ([stones-identity.md](stones-identity.md)). **Redrawn 2026-11-02**: 川 in ink ([kawa-identity.md](kawa-identity.md)), from the same shapes as the panel and the menu bar. **Ground darkened 2026-11-19** to `deepCharcoal`, so the tile stands out in a Dark mode alert. | Settled. The icon takes no state color, and River has had no accent since 2026-11-30 ([color.md](color.md)). |
| **Menu bar glyphs** | **Shipped 2026-09-17** ([0028](../planning/0028_identity-implementation.md)): River's five-slat template images for the three cycle states; the warning, downloading, and loading states keep their SF Symbols. **Replaced 2026-09-24** ([0029](../planning/0029_pixel-identity.md)) by the pixel r. **Replaced 2026-10-14** by the stones ([stones-identity.md](stones-identity.md)), then **2026-11-02 and 2026-11-04** by 川 ([kawa-identity.md](kawa-identity.md)): Ready is 川; Listening adds a red recording dot, and Transcribing turns it to muted ink. | Settled. 18 pt assets generated from `KawaMark` and `Constants`; they never animate. |
| **Recording HUD** | **Shipped 2026-09-17** ([0028](../planning/0028_identity-implementation.md)): `RiverIndicatorView` — three strands in a charcoal capsule, driven by the live input level, with the ink crest while transcribing. **Mark replaced 2026-09-24** ([0029](../planning/0029_pixel-identity.md)): the pixel r drops into a turquoise 4×4 meter of independent columns while listening and returns to the r under the ink crest while transcribing, in a 64×56 rounded panel (**mark replaced again 2026-10-14** by the stones, [stones-identity.md](stones-identity.md): the r holds, then morphs into three turquoise level bars that hold still in silence); toasts (0018) and the loading label (0004) in their own rectangle below. The 0017 canceled-notice bleed is fixed. **Resurfaced 2026-10-09:** a 48 pt square 8 pt above the Dock; messages above the mark, dropping to its place once it has faded; every floating surface blurred under a deep charcoal tint ([color.md](color.md)). **Light surface 2026-10-15:** in Light mode the same build in mist, with charcoal text and the deep accent. **Mark replaced 2026-11-02** by 川 and Glass, monochrome ([kawa-identity.md](kawa-identity.md)); **surface 2026-11-04:** every floating surface an opaque sheet lit from the upper left. | Remaining: the insert moment once streaming exists (0025). The gate gap at `.loading → .ready` and the menu-bar warning after a gate-declined activation went with the gate (2026-11-21, [0004](../planning/0004_model-loading-indicator.md)): a dictation always starts, and a status with the model's ring speaks once a dictation ends before the model is ready, in the mark's place since 2026-11-24, where the cycle errors show too ([0004](../planning/0004_model-loading-indicator.md), Update 2026-11-24). |
| **Sound cues** | System sounds behind `playFeedbackSounds` (0016), **off by default** per principle 5, with a distinct cancel cue (0017). | Three short custom cues (start, stop, cancel) that share one timbre — crisp, not watery; under 200 ms; identical loudness. Move the sound names into `Constants` when replacing them (open follow-up on PR #31). |
| **Onboarding and Settings** | Settings is River's own panel ([0036](../planning/0036_settings-and-shortcuts.md)). **Since PR 12** onboarding is the setup wizard, in the same window style: permissions, a model, the shortcut and a trial, opened once by 川 and one ripple ([0040_onboarding-wizard-look.md](../planning/0040_onboarding-wizard-look.md)). | Copy and rhythm pass, the icon in the onboarding header, and the 0004 loading-copy refinement ("Preparing model…" instead of "Loading…"; done for the HUD and the menu bar in [0029](../planning/0029_pixel-identity.md); since PR 11 the status ring and its words carry it in the menu, Settings and beside the indicator, [0004](../planning/0004_model-loading-indicator.md)). No new chrome. |
| **README / GitHub page** | Text README with two screenshots. | **Deferred until the in-app identity exists.** Then: color, the icon, a short looping capture of the HUD, and the install command above the fold. Do not design the page before the app. |
| **DMG background** | Plain. | The icon and an arrow. Last. |

## Constraints to respect

- The three architecture seams stay put: identity work is additional observers of `AppState`, never new callers into `RiverSession` ([../architecture/river-session.md](../architecture/river-session.md)).
- Every timing that matters (fade durations, cue lengths) lives in `Constants`, not inline, per `AGENTS.md` rule 5.
- No new dependencies for animation or audio without a decision record in [../decisions/](../decisions/_index.md); SwiftUI and AVFoundation cover the surfaces above.
- Nothing here changes the bundle ID, the feed URL, or the cask — those are fixed by [0027](../planning/0027_project-naming.md).

## Open decisions

Settle these in the phase and record the answer here or in the surface's planning item.

- **Motion implementation:** settled 2026-09-17 — SwiftUI throughout. The indicator is a `TimelineView(.animation)` over a `Canvas`, with every number in a pure, unit-tested `RiverIndicatorPresentation`; no Core Animation, no `Timer`, no frame `Task`.
- **Accent color:** settled 2026-09-16: charcoal plus vivid turquoise (OKLCH hue 196), `#148284` on light and `#31C8CA` on dark grounds; pressed controls take white text on the light value and charcoal text on the dark one. See [identity-studies.md](identity-studies.md). The dark value was brightened to `#00E7E9` on 2026-10-09 to hold contrast on the blurred HUD surface. **Retired 2026-11-30** (maintainer): no surface read it any more, so River has no accent ([color.md](color.md), No accent).
- **Glyphs:** River's own family: 川 ([kawa-identity.md](kawa-identity.md)), since 2026-11-02; the stones before it ([stones-identity.md](stones-identity.md)).
- **Cues:** custom recordings, or synthesized in code for zero asset weight?
- **Streaming preview:** should the HUD hint at continuous insertion before 0025 ships, or stay honest about paste-at-the-end?

## Sequence

After the first River build has been smoked on-device: ~~icon and menu bar glyphs → HUD motion pass~~ (both landed 2026-09-17 in [0028](../planning/0028_identity-implementation.md), together with the accent tokens) → sound cues → onboarding and Settings pass → README/page → DMG background. Each step is one planning item (`0028` onward) and one PR; none of them blocks a release. The two items deferred from the HUD pass, the sub-second gate gap at `.loading → .ready` and the menu-bar warning after a gate-declined activation, went with the gate on 2026-11-21 ([0004](../planning/0004_model-loading-indicator.md)).

## Related

- [../planning/0027_project-naming.md](../planning/0027_project-naming.md) — why the name, and the identifiers the design must not touch
- [../planning/0002_recording-indicator-hud.md](../planning/0002_recording-indicator-hud.md), [0018](../planning/0018_transient-error-toasts.md), [0020](../planning/0020_mic-level-meter.md) — the HUD, its toasts, and its meter
- [../planning/0016_recording-sound-cues.md](../planning/0016_recording-sound-cues.md) — the cue toggle and the current sounds
- [../planning/0004_model-loading-indicator.md](../planning/0004_model-loading-indicator.md) — the loading-copy refinement
- [../architecture/app-state-and-menu-bar.md](../architecture/app-state-and-menu-bar.md) — the seam every surface observes
