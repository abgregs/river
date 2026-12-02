# The 川 mark and Glass: results on device (0035)

The smoke rounds of [0035](0035_kawa-identity-and-indicator-styles.md), 2026-11-02 to 2026-11-04, split from it (2026-11-30) to keep each doc under 150 lines.

## Results (on device)

**Build checks (2026-11-02).** `swift build` clean (its `River.icns` "unhandled file" warning is pre-existing on `main`); `swift test` all passing; `make verify` passed, including the glyphs, the icon and the Glass metallib.

**Smoke round 1 (2026-11-02).** The maintainer ran the build with `make install` on a MacBook Air with the built-in microphone.

- **AC 4 failed as tuned.** The hum of the room's air conditioning registered as soft or normal speech in both styles, so the indicator was never still; once the air conditioning stopped, the indicator sat still. Low speech drove both styles most of the way, normal and raised speech were barely distinct, and Stream was bounded by the mark's height.
- **Glass:** frosted (silence) and cleared (speech) were not distinct enough at 1×.

**Measured levels.** To find where real speech falls, a temporary log wrote every buffer's level, and the trace was replayed through the real engine offline (both removed before commit). Per-buffer RMS, buffers of about 10 ms, the built-in microphone, eight recordings: silence, low, normal and raised speech, two of each.

| Recording | Level (dBFS) |
|---|---|
| Quiet room | p50 −62, p90 −60 |
| Low speech | p90 −41 / −37 |
| Normal speech | p90 −36 / −31.5 |
| Raised speech | p90 −22; p99 −14 to −16 |

The maintainer noted that the raised takes are the least reliable: they were spoken closer to the microphone, at a varying volume. The only ripples in the silent recordings came from the key click just before release.

**Causes found.**

- The ceiling, −28 dBFS, sat below normal speech, so normal speech filled the scale.
- `inputLevelReferenceRMS` 0.08 clipped the level at about −22 dBFS, below raised speech.
- The 14 Hz throttle emitted whichever ~10 ms buffer came last, often the gap between syllables rather than the syllable.
- The Glass tiers were tuned on the study's simulated 0–1 voice; on the old scale the loud tier began at about −37 dBFS, and the firing threshold sat at about −46 dBFS.

**Calibration (2026-11-02).** Chosen by replaying the trace through the real engine; approved by the maintainer.

- Ceiling −16 dBFS (was −28); curve 1.5 (new; was linear).
- Peak hold: each emission carries the loudest buffer since the last (`MicrophoneCapability.emitLevel`).
- `inputLevelReferenceRMS` 0.25 (was 0.08), so the level clips at about −12 dBFS, above the ceiling.
- The floor (−50 dBFS) and the Glass tier boundaries (0.32, 0.60) are unchanged. The firing threshold now sits at about −40 dBFS.
- The replay predicted: low speech mostly soft ripples (11 of 13), Stream about ⅓ of the band; normal mostly normal (11 of 15), about ½; raised mostly loud (15 of 23), about 90 %, past the mark.
- Stream's band rose from 32 to 40 pt so raised speech rises past the 30 pt mark (maintainer's request).
- A Stream silence variant, a dim centre row drawn inside the strokes only, was tried after round 1. The maintainer rejected it in round 2 (it looked worse); silence stays one cell either side.

**Smoke round 2 (2026-11-03).** Run on the calibrated build. The maintainer judged the thresholds for low, normal and raised speech "excellent". The air-conditioning hum was not present, so the new firing threshold was not verified against it.

**Menu bar dots (2026-11-04).** The maintainer judged the red and the muted dot good; the fade between them did not show, and was removed.

**Smoke round 3 (2026-11-04), on the PR build.** The PR's checks passed: the icon and the Ready glyph (AC 1), a dead microphone (AC 5), Reduce Motion (AC 7) and the dots in both modes, with one bug. In Light mode the entrance pulsed: as the frost formed, the strokes went from muted to near full ink and back to muted, where Dark mode settles smoothly; the exit had the same flaw, less visibly. **Cause:** the shader aimed the ink at its cleared strength (0.9) until the frost had formed, so the strokes brightened under the thin frost and dimmed as it thickened. Measured as the strokes' CIE L* distance from the ground on rendered frames: muted 11.9, a peak of 20.3, settled 14.3 in Light mode; 26.0, 36.4 and 26.1 in Dark, which pulses too. The timing is the same in both modes. A first fix, mirroring the veil, left the pulse in place. **Fix:** the strokes as seen through the frost move straight between muted and their strength ([../design/kawa-identity.md](../design/kawa-identity.md)); peaks now 0.0 L* in Light and 0.2 in Dark. `frostFormsInOneMove`, in the env-gated snapshot suite, fails on the old shader in both modes. Separately, the light veil now mirrors the dark one, the tint moved 16 % toward the text color, so the light frost shows as it forms, and the light ripples mirror the dark ones in charcoal, at amounts that measure as strong as Dark's ([../design/color.md](../design/color.md)); `PaletteTests` holds the colors to the mirror. Dark mode's colors are unchanged, and every dark held frame but the frost forming renders identically.

**Smoke round 4 (2026-11-04).** The entrance and the exit's timing looked good, and the ripples' strength improved. Two Light-mode findings: the ripple light read slightly too dark, now charcoal lifted 15 % toward the tint (then 35 %, with the far side's blend toward white cut from 40 % to 20 %, after the next check); and at the very end of the exit the fill seemed to drop out, leaving the bright rim over the dark desktop. **Cause:** the panel's opacity reached each layer of its surface on its own, so the rim, where layers stack, outlasted the fill: at a quarter opacity the rim measured 19.5 L* above the fill. **Fix:** the light panel is flattened before it fades; `lightRimFadesWithFill` holds the gap under 3 L*. Dark mode, with the same layering, is left as approved.

**Not yet recorded on device:** preparing (AC 6), and the light entrance after the fix. *AC 6 moved to PR 11 ([current-focus.md](current-focus.md), item 11).*

## Related

- [0035_kawa-identity-and-indicator-styles.md](0035_kawa-identity-and-indicator-styles.md): the plan, its decisions and acceptance criteria
- [../design/kawa-identity.md](../design/kawa-identity.md): the identity as built
