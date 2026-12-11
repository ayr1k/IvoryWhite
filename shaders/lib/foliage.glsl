#ifndef IVORY_FOLIAGE
#define IVORY_FOLIAGE
#include "/lib/options.glsl"
#include "/lib/atlas_filter.glsl"

// The darker layer is painted into the same cutout in both render passes.
// A leaf carries one depth even when the camera looks up through the canopy.
vec4 canopyTexel(sampler2D atlas, vec4 base, vec2 uv, vec2 dx, vec2 dy,
                 vec2 center, vec2 radius, vec3 worldCell, out float interior) {
    vec4 outer = atlasTexelCoverage(atlas, base, uv, dx, dy, center, radius);
    interior = 0.0;
#ifdef VOLUMETRIC_FOLIAGE
    if (FOLIAGE_DENSITY > 0 && outer.a < 0.96 && min(radius.x, radius.y) > 0.00001) {
        uvec3 cell = uvec3(ivec3(worldCell));
        uint seed = (cell.x * 1973u) ^ (cell.y * 9277u) ^ (cell.z * 26699u);
        seed ^= seed >> 7u;
        vec2 flip = mix(vec2(-1.0), vec2(1.0), equal(uvec2(seed & 1u, seed & 2u), uvec2(0)));
        vec2 shift = (vec2((seed >> 4u) & 7u, (seed >> 9u) & 7u) / 7.0 - 0.5) * 0.46;
        vec2 mapped = (uv - center) / radius * flip + shift;
        float margin = 1.0 - max(abs(mapped.x), abs(mapped.y));
        if (margin > 0.0) {
            vec2 innerUV = center + clamp(mapped, -0.94, 0.94) * radius;
            vec4 layer = textureGrad(atlas, innerUV, dx * flip, dy * flip);
            float fill = (1.0 - outer.a) * layer.a * smoothstep(0.0, 0.18, margin) * 0.59
                       * (float(FOLIAGE_DENSITY) * 0.01);
            interior = fill / max(0.001, outer.a + fill);
            outer.rgb = mix(outer.rgb, layer.rgb * 0.79, interior);
            outer.a += fill;
        }
    }
#endif
    return outer;
}

#endif
