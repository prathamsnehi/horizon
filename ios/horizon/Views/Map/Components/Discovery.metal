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

// The tile stores seamless fractal density in alpha. Sample in ground meters
// so motion of the camera never becomes motion of the weather.
static float2 weather(texture2d<half> tile, float2 ground, float time, float resolution) {
    constexpr sampler linearRepeat(coord::normalized, address::repeat, filter::linear);
    float2 wind = float2(3.4, 1.2) * time;
    float2 p = ground - wind;
    float bank = tile.sample(linearRepeat, p / 1950.0).a;
    float2 drift = float2x2(0.8, 0.6, -0.6, 0.8) * (ground - float2(6.8, -1.3) * time);
    float billow = tile.sample(linearRepeat, (drift + 58.0 * bank) / 816.0 + 0.37).a;
    // The detail weights reach zero at these scales across the whole draw.
    float detail = 0.0;
    if (resolution < 15.0) {
        float wisp = tile.sample(linearRepeat, (p.yx - wind + 31.0 * billow) / 327.0).a;
        detail = (wisp - 0.5) * (1.0 - smoothstep(3.0, 15.0, resolution));
    }
    if (resolution < 5.0) {
        float fine = tile.sample(linearRepeat, (ground - float2(5.5, 0.6) * time) / 126.0 + 0.19).a;
        detail += 0.36 * (fine - 0.5) * (1.0 - smoothstep(1.0, 5.0, resolution));
    }
    float density = 0.52 * bank + 0.48 * billow + 0.24 * detail;
    float tone = smoothstep(0.045, 0.86, density);
    return float2(tone, saturate(density + 0.52 * detail));
}

static half coverageAt(float fringe, float shift) {
    return half(smoothstep(0.04, 0.98, fringe + shift * 4.0 * fringe * (1.0 - fringe)));
}

[[ stitchable ]] half4 cloudCover(float2 position, half4 mask, texture2d<half> tile,
                                 float2 screen, float2 meters, float2 metersPerPoint, float perspective,
                                 float time, half4 shade, half4 highlight, float2 center,
                                 float radius, float seed, float progress, half4 accent) {
    if (mask.a < 0.001h) return half4(0);
    float2 ground = groundMeters(position, screen, meters, metersPerPoint, perspective);
    float2 field = weather(tile, ground, time, metersPerPoint.x);
    half opacityOfFog = mix(0.70h, 0.87h, half(field.x));
    half4 fog = mix(shade, highlight, half(field.x)) * opacityOfFog;
    float fringe = float(mask.a - mask.r);
    float shift = (field.y - 0.5) * 0.55;
    half coverage = coverageAt(fringe, shift);
    if (mask.r < 0.001h) return fog * coverage;

    // In premultiplied alpha, white contributes old * (1 - new).
    float previous = saturate(float(mask.r) / max(0.001, 1.0 - fringe));
    half delta = coverageAt(previous, shift) - coverage;
    if (delta < 0.005h) return fog * coverage;

    float expansion = smoothstep(0.25, 0.79, progress);
    float2 p = (ground - center) / radius;
    float r = length(p);
    float a = atan2(p.y, p.x) + seed;
    float edge = 1.0 + 0.11*sin(3*a+0.6) + 0.08*cos(5*a) + 0.045*sin(9*a)
               + 0.025*cos(16*a) + 0.014*sin(27*a) + 0.009*cos(54*a);
    float distance = abs(r - edge * expansion);
    float wave = abs(r - smoothstep(0.10, 0.41, progress) * 0.94);
    float flash = exp(-wave * 34) * (1 - smoothstep(0.23, 0.42, progress));
    float rim = exp(-distance * 19) * (0.55 + 0.25 * sin(17*a + 10*progress))
              + exp(-distance * 118);
    float2 grid = p * 11.0 / (0.7 + 0.4*progress);
    float random = hash21(floor(grid));
    float spark = length(fract(grid) - (0.2 + 0.6*float2(random, hash21(floor(grid)+17.0))));
    float flecks = (1 - smoothstep(0.015, 0.11, spark)) * step(0.72, random)
                 * smoothstep(0.36, 0.58, progress) * (1 - smoothstep(0.03, 0.38, distance));
    float opacity = saturate(flash + rim * smoothstep(0.21, 0.34, progress) + flecks)
                  * smoothstep(0.07, 0.16, progress) * (1 - smoothstep(0.72, 1.0, progress));
    half3 light = mix(accent.rgb, half3(1), half(saturate(rim + flecks)));

    // Cover only the newly discovered ground until the moving front reaches it.
    half hidden = half(smoothstep(-0.06, 0.06, r - mix(-0.06, edge, expansion))
                       * (1 - smoothstep(0.72, 0.86, progress)));
    return mix(fog * (coverage + delta * hidden), half4(light, 1), half(opacity) * delta);
}
