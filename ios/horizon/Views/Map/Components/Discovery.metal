#include <metal_stdlib>
using namespace metal;

// The original atlas contours, evaluated in local map meters.
static float terrainHeight(float2 meters) {
    float u = meters.x / 82.0;
    float v = meters.y / 82.0;
    float hills = sin(u + 0.5*cos(1.2*v)) + cos(v - 0.4*sin(u));
    float ridges = 0.32*sin(2.1*u - v) + 0.19*cos(2.5*v + u);
    return 5.0 * (hills + ridges + 0.04*sin(4.0*u + 4.0*v));
}

static float2 groundMeters(float2 position, float2 screen, float2 meters, float2 stepSize, float perspective) {
    float2 delta = position - screen;
    return meters + delta * stepSize / max(0.1, 1.0 + delta.y * perspective);
}

[[ stitchable ]] half4 contours(float2 position, float2 screen, float2 meters, float2 stepSize, float perspective, half4 ink) {
    float2 p = groundMeters(position, screen, meters, stepSize, perspective);
    float height = terrainHeight(p);
    // Convert distance to the nearest level into points for a fine, even stroke.
    float2 east = groundMeters(position + float2(1, 0), screen, meters, stepSize, perspective);
    float2 south = groundMeters(position + float2(0, 1), screen, meters, stepSize, perspective);
    float2 slope = float2(terrainHeight(east), terrainHeight(south)) - height;
    float spacing = 1.0 / max(length(slope), 0.0001);
    float distance = abs(height - round(height)) * spacing;
    float contour = (1.0 - smoothstep(0.08, 0.65, distance)) * smoothstep(2.0, 5.0, spacing);
    return ink * half(0.19 * contour);
}

static float hash21(float2 p) {
    float3 q = fract(p.xyx * float3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

// Coordinates are local to the reward, with no sampling of the underlying map.
[[ stitchable ]] half4 discovery(float2 position, float2 screen, float2 meters, float2 stepSize,
                                float perspective, float2 center, float radius, float seed,
                                float progress, half4 accent, half4 background, half4 ink) {
    float expansion = smoothstep(0.25, 0.79, progress);
    float2 p = (groundMeters(position, screen, meters, stepSize, perspective) - center) / radius;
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
    half4 lines = contours(position, screen, meters, stepSize, perspective, ink);
    half4 fog = lines + background * (1 - lines.a);
    half hidden = half(smoothstep(-0.03, 0.03, r - edge * expansion)
                       * (1 - smoothstep(0.72, 0.86, progress)));
    return mix(fog * hidden, half4(light, 1), half(opacity));
}
