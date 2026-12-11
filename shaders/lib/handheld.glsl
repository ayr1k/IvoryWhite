
#ifndef IVORY_HANDHELD
#define IVORY_HANDHELD
#include "/lib/local_lights.glsl"

#ifdef DYNAMIC_LIGHT
uniform int heldItemId;
uniform int heldItemId2;
uniform int heldBlockLightValue;
uniform int heldBlockLightValue2;
uniform bool firstPersonCamera;

float levelForHeld(int id, int level) {
    if (id == 11001 || id == 11002) return max(float(level), 11.0) / 15.0;
    if (id == 11003) return max(float(level), 6.0) / 15.0;
    return float(level) / 15.0;
}

vec3 colorForHeld(int id) {
    if (id == 11002) return vec3(0.35, 0.72, 1.00);
    if (id == 11003) return vec3(1.00, 0.16, 0.035);
    return vec3(1.00, 0.59, 0.27);
}

vec3 illuminateFromHand(Surface surface, int item, int blockLight, float side) {
    float level = levelForHeld(item, blockLight);
    if (level <= 0.0) return vec3(0.0);
    vec3 heldPosition = (gbufferModelViewInverse * vec4(side * 0.31, -0.28, -0.51, 1.0)).xyz;
    vec3 offset = heldPosition - surface.position;
    float distanceToLight = length(offset);
    float range = 3.0 + 10.0 * level;
    if (distanceToLight >= range || distanceToLight <= 0.04) return vec3(0.0);
    vec3 direction = offset / distanceToLight;
    float incidence = saturate(dot(surface.normal, direction));
    if (incidence <= 0.0) return vec3(0.0);
    vec3 visibility = vec3(1.0);
#ifdef RT_SHADOWS
    if (distanceToLight > 0.85) {
        vec3 origin = surface.position + receiverNormal(surface) * 0.068;
        visibility = localLightVisibility(origin, heldPosition, 0.19, 0.35, SHADOW_SAMPLES * 2 + 1, ivec3(-1024));
    }
#endif
    return colorForHeld(item) * (localLightAttenuation(level, distanceToLight, range) * incidence * visibility);
}
#endif

bool hasHandheldLight(Surface surface) {
#ifdef DYNAMIC_LIGHT
    return HELD_LIGHT_INTENSITY > 0 && firstPersonCamera && surface.nearTerrain && length(surface.position) < 14.5
        && (levelForHeld(heldItemId, heldBlockLightValue) > 0.0
            || levelForHeld(heldItemId2, heldBlockLightValue2) > 0.0);
#else
    return false;
#endif
}

vec3 handheldIrradiance(Surface surface) {
#ifdef DYNAMIC_LIGHT
    return (illuminateFromHand(surface, heldItemId, heldBlockLightValue, 1.0)
          + illuminateFromHand(surface, heldItemId2, heldBlockLightValue2, -1.0))
         * (float(HELD_LIGHT_INTENSITY) * 0.01);
#else
    return vec3(0.0);
#endif
}
#endif
