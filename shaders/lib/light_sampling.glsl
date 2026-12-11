#ifndef IVORY_LIGHT_SAMPLING
#define IVORY_LIGHT_SAMPLING

uniform sampler2D colortex13;
uniform sampler2D colortex14;

vec4 sampleLocalLight(vec2 uv, Surface surface) {
    bool useLight = acceptsPlacedLight(surface);
#ifdef DYNAMIC_LIGHT
    useLight = useLight || (surface.valid && surface.nearTerrain && length(surface.position) < 14.5);
#endif
    if (!useLight) return vec4(0.0);
    ivec2 size = textureSize(colortex13, 0);
    vec2 at = uv * vec2(size) - 0.5;
    ivec2 origin = ivec2(floor(at));
    vec2 f = fract(at);
    float reach = length(surface.position);
    vec3 normal = receiverNormal(surface);
    float total = 0.0;
    vec4 light = vec4(0.0);
    for (int y = 0; y < 2; ++y) {
        for (int x = 0; x < 2; ++x) {
            ivec2 pixel = clamp(origin + ivec2(x, y), ivec2(0), size - 1);
            vec4 guide = texelFetch(colortex14, pixel, 0);
            if (int(guide.w + 0.5) != surface.material + 1) continue;
            float spatial = mix(1.0 - f.x, f.x, float(x)) * mix(1.0 - f.y, f.y, float(y));
            float agreement = smoothstep(0.82, 0.99, dot(normal, decodeNormal(guide.xy)));
            float depth = exp(-abs(reach - guide.z) / (0.081 + reach * 0.020));
            float weight = spatial * agreement * depth;
            light += texelFetch(colortex13, pixel, 0) * weight;
            total += weight;
        }
    }
    return light * (smoothstep(0.004, 0.26, total) / max(total, 0.004));
}

#endif
