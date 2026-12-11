#ifndef IVORY_RELIEF
#define IVORY_RELIEF

float reliefHeight(ivec2 coordinate, ivec2 lower, ivec2 upper) {
    return luminance(texelFetch(gtexture, clamp(coordinate, lower, upper), 0).rgb);
}

vec3 reliefNormal(vec3 normal, vec2 uv, vec3 position, vec2 spriteCenter, vec2 spriteRadius,
                  float strength, vec2 uvX, vec2 uvY, vec3 posX, vec3 posY) {
    vec2 atlas = vec2(textureSize(gtexture, 0));
    float footprint = max(length(uvX * atlas), length(uvY * atlas));
    float detail = (1.0 - smoothstep(0.32, 1.12, footprint))
                 * (1.0 - smoothstep(6.0, 17.0, length(position)));
    float determinant = uvX.x * uvY.y - uvX.y * uvY.x;
    if (detail <= 0.0 || abs(determinant) < 1e-14 || min(spriteRadius.x, spriteRadius.y) < 0.5 / max(atlas.x, atlas.y))
        return normal;
    vec2 samplePosition = uv * atlas - 0.5;
    ivec2 texel = ivec2(floor(samplePosition));
    ivec2 lower = ivec2(floor((spriteCenter - spriteRadius) * atlas + 0.25));
    ivec2 upper = ivec2(ceil((spriteCenter + spriteRadius) * atlas - 0.25)) - 1;
    if (any(lessThan(upper, lower))) return normal;
    vec2 f = fract(samplePosition);
    vec2 blend = f * f * (3.0 - 2.0 * f);
    float a = reliefHeight(texel, lower, upper);
    float b = reliefHeight(texel + ivec2(1, 0), lower, upper);
    float c = reliefHeight(texel + ivec2(0, 1), lower, upper);
    float d = reliefHeight(texel + ivec2(1, 1), lower, upper);
    vec2 gradient = vec2(mix(b - a, d - c, blend.y), mix(c - a, d - b, blend.x));
    gradient = clamp(gradient * (6.0 * f * (1.0 - f)), vec2(-0.16), vec2(0.16));
    vec3 tangent = normalize((posX * uvY.y - posY * uvX.y) / determinant);
    vec3 bitangent = normalize((posY * uvX.x - posX * uvY.x) / determinant);
    return normalize(normal - (tangent * gradient.x + bitangent * gradient.y) * (strength * detail));
}

#endif
