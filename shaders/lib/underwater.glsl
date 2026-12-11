#ifndef IVORY_UNDERWATER
#define IVORY_UNDERWATER
#include "/lib/water.glsl"
#include "/lib/water_column.glsl"

uniform int isEyeInWater;

float immersionWeight() {
    return smoothstep(0.0, 1.0, texelFetch(colortex9, ivec2(0), 0).a);
}

vec3 waterSunDirection() {
    return -refract(-sunDirection(), vec3(0.0, 1.0, 0.0), 1.0 / 1.333);
}

float waterDepthAtEye() {
    return max(0.0, texelFetch(colortex9, ivec2(0), 0).b);
}

Surface underwaterBoundary(Surface surface, Surface opaque, vec3 direction, out float exitWeight) {
    exitWeight = 0.0;
    if (surface.fluidInterface && surface.material == MAT_WATER && surface.position.y > -0.065) {
        exitWeight = smoothstep(-0.065, 0.055, surface.position.y);
        return surface;
    }
    if (direction.y <= 0.0008) return opaque;
    float level = texelFetch(colortex9, ivec2(1, 0), 0).g;
    float depthFade = 1.0 - smoothstep(31.0, 42.0, waterDepthAtEye());
    if (depthFade <= 0.0) return opaque;
    float solidDistance = opaque.valid ? length(opaque.position) : 148.0;
    float at = waterExitDistance(level, direction.y, solidDistance);
    if (at < 0.0) return opaque;
    vec3 point = direction * at;
    vec2 cells = (point + voxelOffset(cameraPosition)).xz;
    vec2 edge = min(cells, vec2(VOXEL_SIZE.xz) - cells);
    float range = smoothstep(0.0, 4.5, min(edge.x, edge.y));
    exitWeight = waterSurfaceSupport(point) * range * depthFade * smoothstep(0.0, 0.45, solidDistance - at);
    if (exitWeight <= 0.0) return opaque;
    Surface boundary = opaque;
    boundary.position = point;
    boundary.normal = waterNormal(boundary.position, vec3(0.0, 1.0, 0.0), cameraPosition, frameTimeCounter, rainStrength);
    boundary.material = MAT_WATER;
    boundary.fluidInterface = true;
    boundary.valid = true;
    return boundary;
}

float underwaterRayDistance(Surface boundary, Surface opaque, float exitWeight) {
    float solidDistance = opaque.valid ? length(opaque.position) : 148.0;
    return mix(solidDistance, length(boundary.position), exitWeight);
}

float underwaterEyeSky() {
    return saturate(texelFetch(colortex9, ivec2(1, 0), 0).r);
}

float underwaterSunAccess(Surface boundary, float exitWeight) {
    return max(underwaterEyeSky(), exitWeight * sunlightAccess(boundary.light.y));
}

vec3 waterIncident(vec3 position, float level, vec3 light, float incidence, float visibility) {
    float verticalDepth = max(0.0, level - position.y);
    float lightDistance = verticalDepth / max(0.24, light.y);
    vec3 entry = position + light * lightDistance;
    float patternStrength = smoothstep(0.12, 1.4, verticalDepth) * (1.0 - smoothstep(5.0, 20.0, lightDistance))
                          * (1.0 - smoothstep(13.0, 55.0, length(position))) * (1.0 - 0.91 * rainStrength)
                          * smoothstep(0.10, 0.55, incidence) * smoothstep(0.12, 0.70, visibility);
    patternStrength *= float(CAUSTICS_STRENGTH) * 0.01;
    float focus = patternStrength > 0.003 ? waterFocus(entry.xz + cameraPosition.xz, frameTimeCounter,
                                                       lightDistance, true) : 1.0;
    return waterTransmission(lightDistance * 0.65) * (0.90 * mix(1.0, focus, min(1.0, 0.72 * patternStrength)));
}

vec3 waterSkylightTransmission(float verticalDepth) {
    return exp(-max(0.0, verticalDepth) * vec3(0.115, 0.076, 0.054) * (float(WATER_ABSORPTION) * 0.01));
}

vec3 underwaterAmbient(float eyeDepth) {
    return mix(vec3(0.0015, 0.0035, 0.0071), vec3(0.0060, 0.013, 0.026), daylight())
         * (1.0 - 0.38 * rainStrength) * mix(0.07, 1.0, underwaterEyeSky()) * waterSkylightTransmission(eyeDepth);
}

vec3 submergedTransmission(float distanceToSurface) {
    return exp(-min(distanceToSurface, 90.0) * vec3(0.151, 0.081, 0.051) * (float(WATER_ABSORPTION) * 0.01));
}

vec3 waterPathRadiance(vec3 radiance, float distanceThroughWater, float eyeDepth) {
    vec3 attenuation = submergedTransmission(max(0.0, distanceThroughWater));
    return radiance * attenuation + underwaterAmbient(eyeDepth) * (1.0 - attenuation);
}

#ifdef VOLUMETRIC_LIGHT
vec3 waterScatteringStep(vec3 direction, vec3 light, float level, float distanceAlong) {
    vec3 point = direction * distanceAlong;
    float radius = 2.7 + min(3.6, 0.15 * distanceAlong);
    float visibility = volumeShadowVisibility(point, distanceAlong, radius, 0.0);
    float lightDistance = max(0.0, level - point.y) / max(0.24, light.y);
    vec3 tint = visibility > 0.002 ? solarGlassTransmission(point + light * lightDistance, sunDirection(), false) : vec3(1.0);
    return waterTransmission(lightDistance * 0.76) * submergedTransmission(distanceAlong) * visibility * tint;
}
#endif

vec3 scatteredUnderwaterSun(vec3 direction, float distanceToBoundary, float level) {
#ifdef VOLUMETRIC_LIGHT
    float shadowWeight = solarShadowWeight();
    if (UNDERWATER_SHAFT_STRENGTH == 0 || SUN_INTENSITY == 0 || shadowWeight <= 0.0
        || distanceToBoundary <= 0.0 || level == UNKNOWN_WATER_LEVEL) return vec3(0.0);
    vec3 light = waterSunDirection();
    float phase = volumetricSunPhase(dot(direction, light), 0.57);
    vec3 radiance = vec3(0.0);
    float first = 0.0;
    vec3 nearScatter = waterScatteringStep(direction, light, level, first);
    for (int index = 0; index < SHAFT_SAMPLES * 2; ++index) {
        float intervalEnd = volumeIntervalEnd(index, 42.0);
        float last = min(distanceToBoundary, intervalEnd);
        float stride = last - first;
        vec3 farScatter = waterScatteringStep(direction, light, level, intervalEnd);
        vec3 endScatter = mix(nearScatter, farScatter, stride / (intervalEnd - first));
        radiance += (nearScatter + endScatter) * (0.5 * stride);
        if (last >= distanceToBoundary) break;
        first = last;
        nearScatter = farScatter;
    }
    return radiance * sunIrradiance() * vec3(0.016, 0.030, 0.053) * (0.028 + phase * 0.955) * shadowWeight
         * (float(UNDERWATER_SHAFT_STRENGTH) * 0.01);
#else
    return vec3(0.0);
#endif
}

float airScatteringDistance(Surface boundary, Surface opaque) {
    if (boundary.fluidInterface && boundary.material == MAT_WATER) return length(boundary.position);
    return opaque.valid ? length(opaque.position) : 1900.0;
}

vec3 volumeRadiance(vec3 direction, float airDistance, float waterDistance, float immersed, float waterLevel) {
    vec3 scatter = vec3(0.0);
    if (immersed < 0.997) scatter += scatteredSun(direction, airDistance) * (1.0 - immersed);
    if (immersed > 0.003) scatter += scatteredUnderwaterSun(direction, waterDistance, waterLevel) * immersed;
    return scatter;
}

#endif
