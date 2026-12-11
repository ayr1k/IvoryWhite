#ifndef IVORY_INDIRECT
#define IVORY_INDIRECT
#include "/lib/voxel_data.glsl"

#ifdef RT_GI
uniform sampler3D ivoryProbeSampler;

vec3 sampleIrradiance(vec3 grid) {
    vec3 at = grid / float(VOXEL_BRICK_SIZE) - 0.5;
    ivec3 size = textureSize(ivoryProbeSampler, 0);
    ivec3 origin = clamp(ivec3(floor(at)), ivec3(0), size - 2);
    vec3 fraction = clamp(at - vec3(origin), 0.0, 1.0);
    vec3 light = vec3(0.0);
    for (int z = 0; z < 2; ++z) {
        for (int y = 0; y < 2; ++y) {
            for (int x = 0; x < 2; ++x) {
                vec3 weight = mix(1.0 - fraction, fraction, vec3(x, y, z));
                light += texelFetch(ivoryProbeSampler, origin + ivec3(x, y, z), 0).rgb
                       * (weight.x * weight.y * weight.z);
            }
        }
    }
    return light;
}
#endif

vec3 diffuseBounce(Surface surface, vec3 normal) {
#ifdef RT_GI
    if (GI_INTENSITY == 0 || !surface.nearTerrain) return vec3(0.0);
    vec3 position = plantRestPosition(surface);
    float coverage = localLightingCoverage(length(position));
    if (coverage <= 0.0) return vec3(0.0);
    vec3 grid = position + voxelOffset(cameraPosition);
    vec3 radiance = sampleIrradiance(grid + normal * 1.5);
#if GI_SAMPLES >= 2
    radiance = mix(radiance, sampleIrradiance(grid + normal * 4.6), 0.30);
#endif
#if GI_SAMPLES >= 3
    radiance = mix(radiance, sampleIrradiance(grid + normal * 7.5), 0.16);
#endif
    float ambientAccess = smoothstep(0.0, 0.66, max(surface.light.x, surface.light.y));
    return radiance * (0.70 * coverage * ambientAccess) * (float(GI_INTENSITY) * 0.01);
#else
    return vec3(0.0);
#endif
}
#endif
