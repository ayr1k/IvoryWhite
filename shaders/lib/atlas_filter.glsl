#ifndef IVORY_ATLAS_FILTER
#define IVORY_ATLAS_FILTER

vec4 atlasTexelCoverage(sampler2D atlasTexture, vec4 nearest, vec2 uv, vec2 uvX, vec2 uvY,
                        vec2 spriteCenter, vec2 spriteRadius) {
    vec2 atlas = vec2(textureSize(atlasTexture, 0));
    vec2 footprint = (abs(uvX) + abs(uvY)) * atlas;
    float width = max(footprint.x, footprint.y);
    if (width >= 1.45) return nearest;
    vec2 texel = uv * atlas;
    vec2 boundary = floor(texel + 0.5);
    vec2 weight = clamp((texel - boundary) / clamp(footprint * 1.35, 0.01, 1.0) + 0.5, 0.0, 1.0);
    if (all(equal(weight, floor(weight)))) return nearest;

    ivec2 spriteMin = ivec2(floor((spriteCenter - spriteRadius) * atlas + 0.25));
    ivec2 spriteMax = ivec2(ceil((spriteCenter + spriteRadius) * atlas - 0.25)) - 1;
    if (any(lessThan(spriteMax, spriteMin))) return nearest;
    ivec2 upper = ivec2(boundary);
    ivec2 lower = upper - 1;
    vec4 a = texelFetch(atlasTexture, clamp(lower, spriteMin, spriteMax), 0);
    vec4 b = texelFetch(atlasTexture, clamp(ivec2(upper.x, lower.y), spriteMin, spriteMax), 0);
    vec4 c = texelFetch(atlasTexture, clamp(ivec2(lower.x, upper.y), spriteMin, spriteMax), 0);
    vec4 d = texelFetch(atlasTexture, clamp(upper, spriteMin, spriteMax), 0);
    vec4 coverage = mix(mix(a, b, weight.x), mix(c, d, weight.x), weight.y);
    return mix(coverage, nearest, smoothstep(0.82, 1.45, width));
}

vec4 atlasAnisotropic(sampler2D atlasTexture, vec4 nearest, vec2 uv, vec2 uvX, vec2 uvY,
                      vec2 spriteCenter, vec2 spriteRadius) {
    vec2 size = vec2(textureSize(atlasTexture, 0));
    vec2 dx = uvX * size;
    vec2 dy = uvY * size;
    float longest = max(length(dx), length(dy));
    float shortSide = max(0.8, abs(dx.x * dy.y - dx.y * dy.x) / max(longest, 0.01));
    float weight = smoothstep(1.4, 3.1, longest) * smoothstep(1.7, 3.7, longest / shortSide);
    if (weight <= 0.003 || min(spriteRadius.x * size.x, spriteRadius.y * size.y) < 2.0) return nearest;

    float lod = min(float(textureQueryLevels(atlasTexture) - 1),
                    log2(max(1.0, max(shortSide, longest * 0.36))));
    vec2 inset = min(spriteRadius, exp2(lod) * 0.55 / size);
    vec2 lower = spriteCenter - spriteRadius + inset;
    vec2 upper = spriteCenter + spriteRadius - inset;
    vec2 axis = (dot(dx, dx) >= dot(dy, dy) ? uvX : uvY) * 0.32;
    vec4 center = textureLod(atlasTexture, clamp(uv, lower, upper), lod);
    vec4 ends = textureLod(atlasTexture, clamp(uv - axis, lower, upper), lod)
              + textureLod(atlasTexture, clamp(uv + axis, lower, upper), lod);
    return mix(nearest, 0.40 * center + 0.30 * ends, weight);
}

#endif
