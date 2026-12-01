// Glass, the kawa indicator (docs/design/kawa-identity.md): a pane of frost over
// the strokes that the voice ripples and clears. Ported from the Glass study's WebGL fragment
// shader (docs/design/studies/kawa/kawa-glass.template-r1.html, `FRAG`, its proposal branch) to a
// SwiftUI layer effect.
//
// The layer is the strokes at full strength, drawn by `GlassRenderer` at the muted strokes'
// presence. One height field per pixel, from the drops: the layer is sampled through its slope
// (refraction), blurred by the frost the drops' windows have not cleared, set to its ink
// strength, veiled with a fine grain, and lit by the same field. The veil is an overlay on the
// layer, so the panel's own surface shows through between the strokes. The light changes what
// lies under the water there, the stroke or the surface, instead of painting one color over
// both (water study, 2026-11-28).
//
// Built by the Makefile (`xcrun metal`, `xcrun metallib`) into KawaGlass.metallib in the
// bundle's Resources; SwiftPM excludes this file.

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// Floats per drop in `drops`: x, y, time, ring strength, window radius (`GlassRenderer.dropStride`).
constant int STRIDE = 5;

// A ripple's tuning, from `GlassRenderer.arguments`: its size, its front's speed, its rings'
// wavelength and how long it lasts; then how its ring train changes as it travels: how fast it
// spreads, how much shorter its leading ripples are than its trailing ones, and the radius, in
// points, over which a ring loses strength as its circle widens; and the seconds over which its
// rings die down.
struct Ripple {
    float size, speed, wavelength, life, spread, chirp, falloff, decay;
};

// GLSL's smoothstep with the edges reversed, which the study relies on and Metal leaves undefined.
static float ramp(float edge0, float edge1, float x) {
    float t = clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

// One drop's ring at p: a wave leaving the drop, as strong as the drop's tier. The ring train
// spreads with age, short ripples run ahead of long ones, as small ripples do, and a ring
// weakens as its circle widens, since the same energy goes round a longer line.
static float wave(float2 p, float3 d, float strength, float time, Ripple rp) {
    float age = time - d.z;
    if (age < 0.0 || age > rp.life) return 0.0;
    float r = length(p - d.xy), front = rp.speed * sqrt(rp.size) * age, u = r - front;
    float w = (1.5 + 2.6 * strength) * rp.size * (1.0 + rp.spread * age);
    float phase = 6.2831853 * u / (rp.wavelength * rp.size) * (1.0 + rp.chirp * clamp(u / w, -1.5, 1.5));
    return strength * sqrt(rp.falloff / (rp.falloff + r)) * exp(-age / rp.decay) * sin(phase) * exp(-(u * u) / (w * w));
}

// How much one drop has cleared the frost at p. A window opens behind the ring's front out to
// the tier's radius, holds, then fades back to frost. Its clock stops at release, so the frost
// never returns before it lifts.
static float cleared(float2 p, float3 d, float window, float clearTime, Ripple rp, float hold, float fade) {
    float ageC = clearTime - d.z;
    if (ageC < 0.0) return 0.0;
    float r = length(p - d.xy), radius = min(rp.speed * sqrt(rp.size) * ageC, window);
    return ramp(radius + 2.0, radius - 2.0, r) * clamp(radius / 2.0, 0.0, 1.0) * (1.0 - ramp(hold, hold + fade, ageC));
}

static float height(float2 p, device const float *drops, int count, float time, Ripple rp) {
    float h = 0.0;
    for (int i = 0; i + STRIDE <= count; i += STRIDE) {
        h += wave(p, float3(drops[i], drops[i + 1], drops[i + 2]), drops[i + 3], time, rp);
    }
    return h;
}

// A still grain, one cell per pixel at 2x, so the frost reads as frosted glass, not soft focus.
static float grain(float2 p) {
    float2 q = floor(p * 2.0);
    return fract(sin(dot(q, float2(12.9898, 78.233))) * 43758.5453);
}

// A lit band or a shade, 0 to 1, from how far a slope faces the light or away from it. It
// rounds off toward full strength; clipped flat, a strong ring showed a hard-edged stripe.
static float band(float x, float shoulder) {
    return 1.0 - exp(-max(x, 0.0) * shoulder);
}

// The light on the water at a pixel whose color is `col`: a slope `g` facing the light is lit
// and one facing away is shaded; inside the lit band a narrow glint rides the crest, where the
// slope would mirror the light to the eye, less the flat surface's share of it; and under a
// crest (`curve` below 0) the surface gathers light into a line, while under a trough it spreads
// it. It changes what lies under the water here: the lit side lifts that color toward white and
// the far side multiplies it darker, in display light, where the amounts were judged. A ring
// then carries on across a stroke, and the surface keeps its own hue. `form` scales it all.
static half4 shine(half4 col, half4 under, float2 g, float curve, float form, float2 light, float spec,
                   float shoulder, float glint, float glintTightness, float gather,
                   float litAmount, float shadeAmount, float gatherLitAmount, float gatherShadeAmount) {
    float lit = dot(g, light);
    float3 n = normalize(float3(g * 0.8, 1.0)), mirror = normalize(normalize(float3(light, 1.1)) + float3(0.0, 0.0, 1.0));
    float crest = max(pow(max(dot(n, mirror), 0.0), glintTightness) - pow(mirror.z, glintTightness), 0.0);
    float s = clamp(band(lit * spec, shoulder) * 0.5 + glint * crest, 0.0, 1.0);
    float d = band(-lit * spec * 0.6, shoulder), c = -curve * gather;
    float up = clamp(s * litAmount + clamp(c, 0.0, 1.0) * gatherLitAmount, 0.0, 1.0) * form;
    float down = clamp(d * shadeAmount + clamp(-c, 0.0, 1.0) * gatherShadeAmount, 0.0, 1.0) * form;
    float3 seen = pow(max(float3(col.rgb) + float3(under.rgb) * (1.0 - float(col.a)), 0.0), float3(1.0 / 2.2));
    seen = pow((seen + (1.0 - seen) * up) * (1.0 - down), float3(2.2));
    half a = half(smoothstep(0.0, 0.03, max(up, down)));
    return col * (1.0h - a) + half4(half3(seen), 1.0h) * a;
}

// Positions are in the panel's points. The parameters after the layer are `GlassRenderer.arguments`,
// name for name and in its order; a test holds the two together. `light` points toward the light
// the panel's surface shares. `drops` holds x, y, time, ring strength and window radius per drop.
// `flat` is 1 under Reduce Motion: no ripples, and `clearing`, the level held from release, alone
// clears the frost. `under` is the panel's tint, which shows between the strokes.
[[ stitchable ]] half4 kawaGlass(float2 position, SwiftUI::Layer layer,
                                 float time, float clearTime, float form, float inkUp,
                                 float frost, float blur, float veilAmount, float grainAmount,
                                 float muted, float inkFrost, float inkClear,
                                 float refract, float spec, float2 light,
                                 float size, float speed, float wavelength, float life, float hold, float fade,
                                 float spread, float chirp, float falloff,
                                 float shoulder, float glint, float glintTightness, float gather,
                                 float flat, float clearing,
                                 half4 veil, half4 under,
                                 float litAmount, float shadeAmount, float gatherLitAmount, float gatherShadeAmount,
                                 device const float *drops, int count) {
    float2 p = position;
    Ripple rp = { size, speed, wavelength, life, spread, chirp, falloff, 0.55 * sqrt(size) };
    // Windows overlap as a union, not a sum: two drops never clear more than one.
    float clear = 0.0;
    for (int i = 0; i + STRIDE <= count; i += STRIDE) {
        clear = max(clear, cleared(p, float3(drops[i], drops[i + 1], drops[i + 2]), drops[i + 4], clearTime, rp, hold, fade));
    }
    // The surface here: its slope, which bends and lights, and its curvature, which gathers
    // light on what lies under it or spreads it.
    const float e = 0.08;
    float hc = height(p, drops, count, time, rp);
    float hx1 = height(p + float2(e, 0.0), drops, count, time, rp), hx0 = height(p - float2(e, 0.0), drops, count, time, rp);
    float hy1 = height(p + float2(0.0, e), drops, count, time, rp), hy0 = height(p - float2(0.0, e), drops, count, time, rp);
    float2 g = float2(hx1 - hx0, hy1 - hy0) / (2.0 * e) * (1.0 - flat);
    float curve = (hx1 + hx0 + hy1 + hy0 - 4.0 * hc) / (e * e) * (1.0 - flat);
    clear = mix(clear, clearing * 1.4, flat);
    float2 at = p - g * refract;

    // Frost is a blur that grows: its radius and its veil scale with how far the glass has formed
    // and how much of it the voice has cleared here. At radius 0 the strokes are sharp.
    float open = clamp(clear, 0.0, 1.0);
    float fro = form * frost * (1.0 - open);
    float radius = blur * fro;
    half4 col = half4(0.0);
    for (int i = 0; i < 12; i++) {
        float a = float(i) * 2.39996, rr = radius * sqrt((float(i) + 0.5) / 12.0);
        col += layer.sample(at + float2(cos(a), sin(a)) * rr);
    }
    col /= 12.0;

    // Ink: muted at first, rising with the frost to its strength, which is dimmer under the
    // frost than where the voice has cleared it. The strokes as seen through the veil move
    // straight from muted to that strength, so they never brighten under a thin veil and dim as
    // it thickens. Aiming at the cleared ink until the frost had formed pulsed the entry and the
    // exit (maintainer, on device, 2026-11-04).
    float target = mix(inkFrost, inkClear, open);
    float veiled = veilAmount * fro, veiledFormed = veilAmount * frost * (1.0 - open);
    col *= half((muted + (target * (1.0 - veiledFormed) - muted) * inkUp) / (1.0 - veiled));

    // The grained veil, an overlay, premultiplied.
    half v = half(veilAmount * fro * (1.0 + grainAmount * (grain(p) - 0.5) * 2.0));
    col = col * (1.0h - v) + half4(veil.rgb, 1.0h) * v;

    // The light.
    return shine(col, under, g, curve, form, light, spec, shoulder, glint, glintTightness, gather,
                 litAmount, shadeAmount, gatherLitAmount, gatherShadeAmount);
}

// The setup wizard's opening (planning 0040's look, The opening): one drop on 川 in a still
// field of the window's tint, with the indicator's wave and light. Positions are in the
// window's points; the water is the indicator's enlarged `scale` times, so the field is read at
// `position / scale` and the rings keep their proportion to the larger mark. No frost: the
// layer is the field and the mark at the strength `SetupOpening` fades it to. The drop's
// strength dies down between `ringFrom` and `ringTo` seconds after it lands, so the water is
// still before the first step fades in. The parameters after the layer are
// `SetupOpening.arguments`, name for name and in its order; a test holds the two together.
[[ stitchable ]] half4 kawaOpening(float2 position, SwiftUI::Layer layer,
                                   float time, float scale, float2 drop, float dropTime, float strength,
                                   float ringFrom, float ringTo,
                                   float size, float speed, float wavelength, float life,
                                   float spread, float chirp, float falloff, float decay,
                                   float refract, float spec, float2 light,
                                   float shoulder, float glint, float glintTightness, float gather,
                                   half4 under,
                                   float litAmount, float shadeAmount, float gatherLitAmount, float gatherShadeAmount) {
    float2 p = position / scale;
    Ripple rp = { size, speed, wavelength, life, spread, chirp, falloff, decay };
    float3 d = float3(drop / scale, dropTime);
    float s = strength * (1.0 - ramp(ringFrom, ringTo, time - dropTime));
    const float e = 0.08;
    float hc = wave(p, d, s, time, rp);
    float hx1 = wave(p + float2(e, 0.0), d, s, time, rp), hx0 = wave(p - float2(e, 0.0), d, s, time, rp);
    float hy1 = wave(p + float2(0.0, e), d, s, time, rp), hy0 = wave(p - float2(0.0, e), d, s, time, rp);
    // The wave comes to a point where the drop lands, where its slope turns about at once and
    // its curvature peaks: a speck of light and shade too small to see on the indicator, and a
    // dot at this size. The water is flat over that point's 6 points, under a fifth of a ring.
    float core = ramp(0.0, 1.0, length(p - d.xy));
    float2 g = float2(hx1 - hx0, hy1 - hy0) / (2.0 * e) * core;
    float curve = (hx1 + hx0 + hy1 + hy0 - 4.0 * hc) / (e * e) * core;
    half4 col = layer.sample(position - g * refract * scale);
    return shine(col, under, g, curve, 1.0, light, spec, shoulder, glint, glintTightness, gather,
                 litAmount, shadeAmount, gatherLitAmount, gatherShadeAmount);
}
