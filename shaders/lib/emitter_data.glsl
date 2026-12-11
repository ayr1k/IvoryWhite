#ifndef IVORY_EMITTER_DATA
#define IVORY_EMITTER_DATA

uint encodeEmitter(float level, vec3 color, float height) {
    uvec3 channels = uvec3(round(clamp(color, 0.0, 1.0) * 31.0));
    return (uint(round(clamp(level, 0.0, 15.0))) << 25u)
         | (channels.r << 20u) | (channels.g << 15u) | (channels.b << 10u)
         | (uint(round(clamp(height, 0.0, 1.0) * 15.0)) << 6u);
}

float emitterLevel(uint light) {
    return float(light >> 25u) / 15.0;
}

vec3 emitterColor(uint light) {
    return vec3((light >> 20u) & 31u, (light >> 15u) & 31u, (light >> 10u) & 31u) / 31.0;
}

float emitterHeight(uint light) {
    return float((light >> 6u) & 15u) / 15.0;
}
#endif
