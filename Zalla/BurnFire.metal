#include <metal_stdlib>
using namespace metal;

// Procedural Burn It All fire for SwiftUI colorEffect / distortionEffect.
// Stitchable functions only, so Xcode compiles this into the app's default metallib.

static float hash21(float2 p) {
    float3 p3 = fract(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

static float2 hash22(float2 p) {
    float3 p3 = fract(float3(p.xyx) * float3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

static float valueNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static float2 mod289(float2 x) {
    return x - floor(x * (1.0 / 289.0)) * 289.0;
}

static float3 mod289(float3 x) {
    return x - floor(x * (1.0 / 289.0)) * 289.0;
}

static float3 permute(float3 x) {
    return mod289(((x * 34.0) + 1.0) * x);
}

// Classic 2D simplex noise, roughly -1 to 1.
static float snoise(float2 v) {
    const float4 C = float4(0.211324865405187, 0.366025403784439,
                            -0.577350269189626, 0.024390243902439);
    float2 i = floor(v + dot(v, C.yy));
    float2 x0 = v - i + dot(i, C.xx);
    float2 i1 = (x0.x > x0.y) ? float2(1.0, 0.0) : float2(0.0, 1.0);
    float4 x12 = x0.xyxy + C.xxzz;
    x12.xy -= i1;
    i = mod289(i);
    float3 p = permute(permute(i.y + float3(0.0, i1.y, 1.0)) + i.x + float3(0.0, i1.x, 1.0));
    float3 m = max(0.5 - float3(dot(x0, x0), dot(x12.xy, x12.xy), dot(x12.zw, x12.zw)), 0.0);
    m = m * m;
    m = m * m;
    float3 x = 2.0 * fract(p * C.www) - 1.0;
    float3 h = abs(x) - 0.5;
    float3 ox = floor(x + 0.5);
    float3 a0 = x - ox;
    m *= 1.79284291400159 - 0.85373472095314 * (a0 * a0 + h * h);
    float3 g;
    g.x = a0.x * x0.x + h.x * x0.y;
    g.yz = a0.yz * x12.xz + h.yz * x12.yw;
    return 130.0 * dot(m, g);
}

static float fbm(float2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 5; i++) {
        v += a * snoise(p);
        p = p * 2.03 + float2(1.7, 9.2);
        a *= 0.5;
    }
    return v;
}

static float fbm01(float2 p) {
    return clamp(0.5 + 0.5 * fbm(p), 0.0, 1.0);
}

static float3 fireRamp(float heat) {
    float h = clamp(heat, 0.0, 1.0);
    float3 c = mix(float3(0.04, 0.0, 0.0), float3(0.55, 0.04, 0.01), smoothstep(0.00, 0.18, h));
    c = mix(c, float3(0.92, 0.16, 0.02), smoothstep(0.18, 0.38, h));
    c = mix(c, float3(1.00, 0.42, 0.04), smoothstep(0.38, 0.58, h));
    c = mix(c, float3(1.00, 0.78, 0.18), smoothstep(0.58, 0.78, h));
    c = mix(c, float3(1.00, 0.96, 0.78), smoothstep(0.78, 0.92, h));
    c = mix(c, float3(1.00, 1.00, 0.96), smoothstep(0.92, 1.00, h));
    return c;
}

static float burnJag(float x, float time) {
    float n1 = fbm(float2(x * 7.5, time * 0.85));
    float n2 = snoise(float2(x * 18.0, time * 1.6));
    float n3 = valueNoise(float2(x * 42.0, time * 2.4));
    return (n1 * 0.62 + n2 * 0.26 + (n3 - 0.5) * 0.22);
}

static float emberField(float2 uv, float2 size, float time, float strength) {
    float glow = 0.0;
    float aspect = size.x / max(size.y, 1.0);
    for (int i = 0; i < 22; i++) {
        float fi = float(i);
        float2 seed = hash22(float2(fi, 17.3));
        float speed = 0.22 + seed.y * 0.55;
        float life = fract(seed.x + time * speed * 0.35);
        float x = fract(seed.x * 1.7 + 0.08 * sin(time * 2.1 + fi));
        float y = 1.0 - life;
        float2 pos = float2(x, y);
        float2 d = (uv - pos) * float2(aspect, 1.0) * size.y;
        float radius = 1.1 + seed.y * 2.4;
        float spark = exp(-dot(d, d) / (radius * radius * 2.8));
        float twinkle = 0.55 + 0.45 * sin(time * 11.0 + fi * 2.7);
        glow += spark * twinkle * (1.0 - life * 0.35);
    }
    return glow * strength;
}

/// Full-screen fire, charred burn edge, smoke, and embers. Alpha is 0 where the live page should still show.
[[ stitchable ]] half4 zallaBurnFire(
    float2 position,
    half4 color,
    float2 size,
    float time,
    float progress,
    float intensity,
    float burnFront,
    float smokeAmount,
    float settle
) {
    float2 safeSize = max(size, float2(1.0));
    float2 uv = position / safeSize;
    float yFromBottom = 1.0 - uv.y;
    // SwiftUI always passes the source pixel. Keep the parameter live without tinting the fire.
    float keepSource = float(color.a) * 0.0;
    float t = clamp(progress, 0.0, 1.0);
    float fire = clamp(intensity, 0.0, 1.0);
    float front = burnFront;
    float jag = burnJag(uv.x, time) * (0.045 + 0.03 * fire);
    float edge = front + jag;
    float dist = yFromBottom - edge;

    // Domain-warped turbulent fire rising from the consumed region.
    float2 flow = float2(uv.x * 3.4, yFromBottom * 2.6 - time * 1.55);
    float2 warp = float2(
        fbm(flow + float2(0.0, time * 0.35)),
        fbm(flow + float2(5.2, 1.3) - time * 0.22)
    );
    float2 p = flow + warp * 0.55;
    float n = fbm01(p);
    float nFine = fbm01(p * 2.4 + float2(time * 0.4, -time * 1.1));
    float tongues = fbm01(float2(uv.x * 6.5 + warp.x, yFromBottom * 3.8 - time * 2.1));

    float riseMask = smoothstep(0.0, 0.18, fire) * (0.35 + 0.65 * fire);
    float heightFalloff = pow(clamp(1.0 - (yFromBottom - min(edge, 0.92)) * 1.15, 0.0, 1.0), 1.15);
    float body = n * 0.62 + nFine * 0.23 + tongues * 0.28;
    float density = clamp((body - 0.28) * 1.85, 0.0, 1.0) * heightFalloff * riseMask;

    // Licking tongues that still climb over the unburned page.
    float lickHeight = 0.16 + 0.34 * fire;
    float lick = 0.0;
    if (dist > 0.0) {
        float lickMask = 1.0 - smoothstep(0.0, lickHeight, dist);
        float lickNoise = fbm01(float2(uv.x * 8.0, yFromBottom * 5.0 - time * 2.6));
        lick = lickMask * pow(lickNoise, 1.35) * fire;
        density = max(density, lick * 0.92);
    }

    float heat = clamp(density * (0.55 + 0.55 * (1.0 - yFromBottom * 0.45)) + fire * 0.12 * heightFalloff, 0.0, 1.0);
    float3 flame = fireRamp(heat);
    float core = smoothstep(0.62, 0.95, heat) * fire;
    flame += float3(1.0, 0.92, 0.55) * core * 0.35;

    // Charred glowing burn edge.
    float edgeBand = exp(-abs(dist) * 38.0);
    float charBand = exp(-abs(dist) * 16.0);
    float3 charColor = mix(float3(0.08, 0.03, 0.02), float3(0.42, 0.16, 0.05), fbm01(float2(uv.x * 14.0, time)));
    float3 glowColor = mix(float3(1.0, 0.28, 0.04), float3(1.0, 0.86, 0.35), edgeBand);
    float edgeGlow = edgeBand * (0.55 + 0.45 * fire) * (1.0 - settle);

    // Smoke after the blaze, rising dark wisps.
    float2 smokeP = float2(uv.x * 2.6, yFromBottom * 1.8 - time * 0.55);
    float smokeN = fbm01(smokeP + fbm(smokeP * 1.4) * 0.4);
    float smokeMask = smokeAmount * smoothstep(0.15, 0.85, smokeN) * (0.35 + 0.65 * yFromBottom);
    float3 smokeColor = float3(0.07, 0.06, 0.055) + float3(0.08, 0.04, 0.02) * smokeN;

    float embers = emberField(uv, safeSize, time, fire * (0.35 + 0.65 * smoothstep(0.2, 0.7, t)));
    float3 emberColor = float3(1.0, 0.62, 0.18) * embers + float3(1.0, 0.9, 0.55) * embers * embers;

    float burned = 1.0 - smoothstep(-0.012, 0.03, dist);
    float3 rgb = float3(0.0);
    float alpha = 0.0;

    if (burned > 0.001) {
        float3 voidColor = mix(float3(0.02, 0.01, 0.008), flame, clamp(density * 1.15, 0.0, 1.0));
        voidColor = mix(voidColor, smokeColor, smokeMask * 0.85);
        voidColor += emberColor;
        voidColor += glowColor * edgeGlow * 0.35;
        rgb = mix(rgb, voidColor, burned);
        alpha = max(alpha, burned);
    }

    // Unburned page: transparent, with licking fire and a hot rim.
    float live = 1.0 - burned;
    if (live > 0.001) {
        float3 liveRgb = flame * lick + glowColor * edgeGlow + emberColor * 0.45;
        float liveA = clamp(lick * 0.88 + edgeGlow * 0.95 + embers * 0.55, 0.0, 1.0);
        rgb = mix(rgb, liveRgb, live);
        alpha = max(alpha, liveA * live);
    }

    // Char just ahead of the edge so the page looks eaten, not cut.
    float charAhead = live * charBand * (0.55 + 0.45 * fire);
    rgb = mix(rgb, charColor, charAhead * 0.72);
    alpha = max(alpha, charAhead);

    rgb += glowColor * edgeGlow;
    alpha = max(alpha, edgeGlow);

    // Heat bloom along the bottom while the fire is alive.
    float bloom = fire * pow(clamp(1.0 - yFromBottom, 0.0, 1.0), 1.6) * 0.28;
    rgb += float3(1.0, 0.32, 0.05) * bloom;
    alpha = max(alpha, bloom * 0.65);

    // Settle into a clean black void.
    float voidMix = smoothstep(0.78, 1.0, t);
    rgb = mix(rgb, float3(0.0), voidMix);
    alpha = mix(alpha, 1.0, voidMix);
    alpha = clamp(alpha + keepSource, 0.0, 1.0);
    rgb = clamp(rgb, 0.0, 1.0);

    return half4(half3(rgb), half(alpha));
}

/// Subtle heat shimmer. Offsets the fire layer so the flames waver instead of sitting still.
[[ stitchable ]] float2 zallaHeatShimmer(
    float2 position,
    float2 size,
    float time,
    float amount
) {
    float2 safeSize = max(size, float2(1.0));
    float2 uv = position / safeSize;
    float yFromBottom = 1.0 - uv.y;
    float wave = snoise(float2(uv.x * 9.0, yFromBottom * 7.0 - time * 2.4));
    float wave2 = snoise(float2(uv.x * 15.0 + 3.1, yFromBottom * 11.0 - time * 3.1));
    float strength = clamp(amount, 0.0, 1.0) * (0.35 + 0.65 * yFromBottom);
    float2 offset = float2(wave * 7.5, wave2 * 4.0) * strength;
    return position + offset;
}
