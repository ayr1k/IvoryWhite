
#ifndef IVORY_WIND
#define IVORY_WIND
#include "/lib/options.glsl"

uniform vec3 cameraPosition;
uniform float frameTimeCounter;
uniform float rainStrength;

vec3 windOffset(vec3 position, int material, int blockId, vec3 centerOffset) {
#ifdef VEGETATION_WIND
    if (blockId == BLOCK_STATIC_CROSS_PLANT || (!isCanopy(material) && !isWindPlant(material))) return vec3(0.0);

    float clock = frameTimeCounter * (2.0 * PI / 3600.0);
    if (isCanopy(material)) {
        vec3 world = position + cameraPosition;
        float phase = dot(world, vec3(0.24, 0.13, 0.17))
                    + 0.44 * sin(dot(world, vec3(-0.098, 0.22, 0.071)));
        float breeze = 0.74 + 0.22 * sin(dot(world.xz, vec2(0.083, -0.058)) - clock * 280.0);
        float motion = sin(phase - clock * 730.0) + 0.24 * sin(1.81 * phase + clock * 1013.0);
        float crosswind = sin(phase * 0.78 - clock * 503.0);
        float fade = 1.0 - smoothstep(42.0, 112.0, length(position));
        // Adjacent leaf faces share a continuous horizontal wind field.
        return vec3(motion, 0.0, 0.64 * crosswind) * (0.045 * breeze * fade * (1.0 + rainStrength * 0.9))
             * (float(LEAF_WIND_STRENGTH) * 0.01);
    }

    bool upper = blockId == BLOCK_TALL_PLANT_UPPER || blockId == BLOCK_SUNFLOWER_HEAD;
    bool tall = upper || blockId == BLOCK_TALL_PLANT_LOWER;
    ivec3 root = ivec3(floor(position + centerOffset + cameraPosition));
    root.y -= upper ? 1 : 0;
    vec3 stem = vec3(root) + 0.5 - cameraPosition;
    float fade = 1.0 - smoothstep(42.0, 112.0, length(stem));
    uint seed = uint(root.x) * 1597334677u ^ uint(root.y) * 3812015801u ^ uint(root.z) * 2798796415u;
    vec2 phase = 2.0 * PI * randomPair(seed);
    // Integer cycle counts keep both waves continuous when the Iris clock wraps.
    vec2 speed = vec2(570.0, 383.0) + 32.0 * floor(randomPair(seed) * 10.0);
    vec2 motion = sin(phase - clock * speed) * vec2(1.0, 0.64);
    float gust = sin(dot(vec3(root).xz, vec2(0.13, 0.081)) - clock * 271.0);
    vec2 wind = mix(motion, vec2(0.61, 0.28) * gust, 0.25);
    float height = 0.5 - centerOffset.y + (upper ? 1.0 : 0.0);
    float tip = saturate(height * (tall ? 0.5 : 1.0));
    float flex = tip * tip * (tall ? 0.165 : 0.143);
    float breeze = (0.76 + 0.18 * gust) * mix(0.72, 1.0, randomFloat(seed));
    return vec3(wind.x, 0.0, wind.y) * (flex * breeze * fade * (1.0 + rainStrength * 0.68))
         * (float(PLANT_WIND_STRENGTH) * 0.01);
#else
    return vec3(0.0);
#endif
}
#endif
