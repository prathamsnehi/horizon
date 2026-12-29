#include <metal_stdlib>
using namespace metal;

static float2 groundMeters(float2 position, float2 screen, float2 meters, float2 metersPerPoint, float perspective) {
    float2 delta = position - screen;
    return meters + delta * metersPerPoint / max(0.1, 1.0 + delta.y * perspective);
}

static float hash21(float2 p) {
    float3 q = fract(p.xyx * float3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

// Seamless 4-octave fractal cloud density with Double-accumulated wrapped UV
// phase offsets so rolling MapAtlas re-anchors are bit-identical everywhere on Earth.
static float2 weather(
    texture2d<half> tile,
    float2 ground,
    float time,
    float resolution,
    float4 phaseA,
    float4 phaseB
) {
    constexpr sampler linearRepeat(coord::normalized, address::repeat, filter::linear);
    float2 wind = float2(3.4, 1.2) * time;
    float2 p = ground - wind;

    float bank = tile.sample(linearRepeat, p / 1950.0 + phaseA.xy).a;

    float2 drift = float2x2(0.8, 0.6, -0.6, 0.8) * (ground - float2(6.8, -1.3) * time);
    float billow = tile.sample(linearRepeat, (drift + 58.0 * bank) / 816.0 + 0.37 + phaseA.zw).a;

    float detail = 0.0;
    if (resolution < 15.0) {
        float wisp = tile.sample(linearRepeat, (p.yx - wind + 31.0 * billow) / 327.0 + phaseB.xy).a;
        detail = (wisp - 0.5) * (1.0 - smoothstep(3.0, 15.0, resolution));
    }
    if (resolution < 5.0) {
        float fine = tile.sample(linearRepeat, (ground - float2(5.5, 0.6) * time) / 126.0 + 0.19 + phaseB.zw).a;
        detail += 0.36 * (fine - 0.5) * (1.0 - smoothstep(1.0, 5.0, resolution));
    }
    float density = 0.52 * bank + 0.48 * billow + 0.24 * detail;
    float tone = smoothstep(0.045, 0.86, density);
    return float2(tone, saturate(density + 0.52 * detail));
}

// World-locked static edge noise (time = 0) so organic cloud fringes stay
// rock-solid on the exact same streets/buildings while inner clouds drift smoothly.
static float staticEdgeShift(
    texture2d<half> tile,
    float2 ground,
    float4 phaseA
) {
    constexpr sampler linearRepeat(coord::normalized, address::repeat, filter::linear);
    float bank = tile.sample(linearRepeat, ground / 1950.0 + phaseA.xy).a;
    float2 rot = float2x2(0.8, 0.6, -0.6, 0.8) * ground;
    float billow = tile.sample(linearRepeat, (rot + 58.0 * bank) / 816.0 + 0.37 + phaseA.zw).a;
    float staticDensity = 0.52 * bank + 0.48 * billow;
    return (staticDensity - 0.5) * 0.42;
}

static float organicEdge(float angle, float seed) {
    float a = angle + seed;
    return 1.0
        + 0.11 * sin(3.0 * a + 0.6)
        + 0.08 * cos(5.0 * a)
        + 0.045 * sin(9.0 * a)
        + 0.025 * cos(16.0 * a)
        + 0.014 * sin(27.0 * a)
        + 0.009 * cos(54.0 * a);
}

// Polynomial smooth minimum for organic metaball cloud-melting between nearby unlocks.
static float smin(float a, float b, float k) {
    if (k <= 0.001) return min(a, b);
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

static float pocketSDF(float2 ground, float2 center, float radius, float seed, float resolution) {
    float2 delta = ground - center;
    float distSq = dot(delta, delta);
    float dist = sqrt(distSq);
    if (radius < 8.0 * resolution) {
        return dist - radius;
    }
    float angle = atan2(delta.y, delta.x);
    return dist - radius * organicEdge(angle, seed);
}

static half coverageAt(float fringe, float shift) {
    return half(smoothstep(0.04, 0.98, fringe + shift * 4.0 * fringe * (1.0 - fringe)));
}

static half4 evaluateFogCore(
    float2 position,
    texture2d<half> tile,
    float2 screen,
    float2 meters,
    float2 metersPerPoint,
    float perspective,
    float time,
    half4 shade,
    half4 highlight,
    float4 phaseA,
    float4 phaseB,
    float2 revealCenter,
    float revealRadius,
    float revealSeed,
    float progress,
    half4 accent,
    float dPrev
) {
    float2 ground = groundMeters(position, screen, meters, metersPerPoint, perspective);
    float resolution = max(0.25, metersPerPoint.x);
    float fringeMeters = clamp(46.0, resolution * 10.0, resolution * 26.0);
    float blendK = min(fringeMeters * 1.4, 58.0);

    // The static pocket buffer takes over only after the final frame is presented.
    bool hasReveal = (revealRadius > 1.0 && progress > 0.0001);
    float dNew = dPrev;
    if (hasReveal) {
        float bound = revealRadius * 1.38 + fringeMeters + blendK;
        float2 diff = ground - revealCenter;
        if (dot(diff, diff) <= bound * bound) {
            float dRev = pocketSDF(ground, revealCenter, revealRadius, revealSeed, resolution);
            dNew = (dPrev > 1e5) ? dRev : smin(dPrev, dRev, blendK);
        }
    }

    // Fast exit for pixels deep inside already-unlocked clear ground.
    if (dNew < -fringeMeters * 0.25 && (!hasReveal || dPrev < -fringeMeters * 0.25)) {
        return half4(0);
    }

    float2 field = weather(tile, ground, time, resolution, phaseA, phaseB);
    // At city altitudes the smallest cloud banks alias into pixel noise.
    field.x = mix(field.x, 0.45, smoothstep(12.0, 55.0, resolution));
    half opacityOfFog = mix(0.70h, 0.87h, half(field.x));
    half4 fog = mix(shade, highlight, half(field.x)) * opacityOfFog;
    float shift = staticEdgeShift(tile, ground, phaseA);

    float newFringe = saturate((dNew + fringeMeters * 0.15) / fringeMeters);
    half coverage = coverageAt(newFringe, shift);

    if (!hasReveal) {
        return fog * coverage;
    }

    float prevFringe = saturate((dPrev + fringeMeters * 0.15) / fringeMeters);
    half delta = max(0.0h, coverageAt(prevFringe, shift) - coverage);
    if (delta < 0.005h) {
        return fog * coverage;
    }

    float expansion = smoothstep(0.25, 0.79, progress);
    float2 p = (ground - revealCenter) / max(1.0, revealRadius);
    float r = length(p);
    float a = atan2(p.y, p.x);
    float edge = organicEdge(a, revealSeed);
    float distEdge = abs(r - edge * expansion);
    float wave = abs(r - smoothstep(0.10, 0.41, progress) * 0.94);
    float flash = exp(-wave * 34.0) * (1.0 - smoothstep(0.23, 0.42, progress));
    float rim = exp(-distEdge * 19.0) * (0.55 + 0.25 * sin(17.0 * (a + revealSeed) + 10.0 * progress))
              + exp(-distEdge * 118.0);
    float2 grid = p * 11.0 / (0.7 + 0.4 * progress);
    float random = hash21(floor(grid));
    float spark = length(fract(grid) - (0.2 + 0.6 * float2(random, hash21(floor(grid) + 17.0))));
    float flecks = (1.0 - smoothstep(0.015, 0.11, spark)) * step(0.72, random)
                 * smoothstep(0.36, 0.58, progress) * (1.0 - smoothstep(0.03, 0.38, distEdge));
    float opacity = saturate(flash + rim * smoothstep(0.21, 0.34, progress) + flecks)
                  * smoothstep(0.07, 0.16, progress) * (1.0 - smoothstep(0.72, 1.0, progress));
    half3 light = mix(accent.rgb, half3(1.0h), half(saturate(rim + flecks)));

    half hidden = half(
        smoothstep(-0.06, 0.06, r - mix(-0.06, edge, expansion))
        * (1.0 - smoothstep(0.72, 0.86, progress))
    );
    return mix(fog * (coverage + delta * hidden), half4(light, 1.0h), half(opacity) * delta);
}

// MARK: - Direct Synchronous CAMetalLayer Render Pass (MapSurface -> FogMetalView)

struct FogUniforms {
    float2 screen;
    float2 meters;
    float2 metersPerPoint;
    float2 viewSize;
    float4 phaseA;
    float4 phaseB;
    float4 shade;
    float4 highlight;
    float4 accent;
    float2 revealCenter;
    float revealRadius;
    float revealSeed;
    float perspective;
    float time;
    float progress;
    float contentScale;
    float fogOpacity;
    int pocketCount;
    float2 _pad;
};

struct FogVertexOut {
    float4 position [[position]];
};

vertex FogVertexOut fogVertex(uint vid [[vertex_id]]) {
    float2 ndc = float2((vid == 1) ? 3.0 : -1.0, (vid == 2) ? 3.0 : -1.0);
    FogVertexOut out;
    out.position = float4(ndc, 0.0, 1.0);
    return out;
}

fragment half4 fogFragment(
    FogVertexOut in [[stage_in]],
    constant FogUniforms &u [[buffer(0)]],
    constant float4 *pockets [[buffer(1)]],
    texture2d<half> tile [[texture(0)]]
) {
    float2 position = in.position.xy / max(0.5, u.contentScale);
    float2 ground = groundMeters(position, u.screen, u.meters, u.metersPerPoint, u.perspective);
    float resolution = max(0.25, u.metersPerPoint.x);
    float fringeMeters = clamp(46.0, resolution * 10.0, resolution * 26.0);
    float blendK = min(fringeMeters * 1.4, 58.0);

    float dPrev = 1e6;
    for (int i = 0; i < u.pocketCount; ++i) {
        float4 pk = pockets[i];
        float r = pk.z;
        if (r <= 0.5) continue;
        float bound = r * 1.38 + fringeMeters + blendK;
        float2 diff = ground - pk.xy;
        if (dot(diff, diff) > bound * bound) continue;
        float d = pocketSDF(ground, pk.xy, r, pk.w, resolution);
        dPrev = (dPrev > 1e5) ? d : smin(dPrev, d, blendK);
    }

    half4 result = evaluateFogCore(
        position,
        tile,
        u.screen,
        u.meters,
        u.metersPerPoint,
        u.perspective,
        u.time,
        half4(u.shade),
        half4(u.highlight),
        u.phaseA,
        u.phaseB,
        u.revealCenter,
        u.revealRadius,
        u.revealSeed,
        u.progress,
        half4(u.accent),
        dPrev
    ) * half(u.fogOpacity);

    // Subtle bottom 96pt scrim for Tab Bar / Map attribution legibility.
    float bottomBand = saturate((position.y - (u.viewSize.y - 96.0)) / 48.0);
    half scrimAlpha = half(bottomBand * 0.45 * u.fogOpacity);
    // Porter-Duff source-over of black(scrimAlpha) over premultiplied result:
    return half4(result.rgb * (1.0h - scrimAlpha), scrimAlpha + result.a * (1.0h - scrimAlpha));
}

// MARK: - SwiftUI Stitchable Shader (Reused by Onboarding Screen 1 HeroUnlockStep)

[[ stitchable ]] half4 cloudCover(
    float2 position,
    half4 color,
    texture2d<half> tile,
    float2 screen,
    float2 meters,
    float2 metersPerPoint,
    float perspective,
    float time,
    half4 shade,
    half4 highlight,
    float4 phaseA,
    float4 phaseB,
    float2 revealCenter,
    float revealRadius,
    float revealSeed,
    float progress,
    half4 accent,
    device const float *pockets,
    int pocketFloatCount
) {
    (void)color;
    float2 ground = groundMeters(position, screen, meters, metersPerPoint, perspective);
    float resolution = max(0.25, metersPerPoint.x);
    float fringeMeters = clamp(46.0, resolution * 10.0, resolution * 26.0);
    float blendK = min(fringeMeters * 1.4, 58.0);

    float dPrev = 1e6;
    int pocketCount = pocketFloatCount / 4;
    for (int i = 0; i < pocketCount; ++i) {
        int base = i * 4;
        float r = pockets[base + 2];
        if (r <= 0.5) continue;
        float2 c = float2(pockets[base], pockets[base + 1]);
        float s = pockets[base + 3];
        float bound = r * 1.38 + fringeMeters + blendK;
        float2 diff = ground - c;
        if (dot(diff, diff) > bound * bound) continue;
        float d = pocketSDF(ground, c, r, s, resolution);
        dPrev = (dPrev > 1e5) ? d : smin(dPrev, d, blendK);
    }

    return evaluateFogCore(
        position,
        tile,
        screen,
        meters,
        metersPerPoint,
        perspective,
        time,
        shade,
        highlight,
        phaseA,
        phaseB,
        revealCenter,
        revealRadius,
        revealSeed,
        progress,
        accent,
        dPrev
    );
}
