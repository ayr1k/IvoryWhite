#ifndef IVORY_WATER_COLUMN
#define IVORY_WATER_COLUMN
#include "/lib/voxel_data.glsl"

uniform usampler3D ivoryWaterSampler;

float waterColumnLevel(vec3 position) {
    vec3 origin = voxelOffset(cameraPosition);
    vec3 at = position + origin;
    ivec3 cell = ivec3(floor(at));
    if (!insideVoxel(cell)) return UNKNOWN_WATER_LEVEL;
    int height = max(0, int(ceil((at.y - 0.06) * float(WATER_HEIGHT_STEPS))));
    int first = height / WATER_HEIGHTS_PER_BRICK;
    for (int brick = first; brick < VOXEL_SIZE.y / VOXEL_BRICK_SIZE; ++brick) {
        uint levels = texelFetch(ivoryWaterSampler, ivec3(cell.x, brick, cell.z), 0).r;
        if (brick == first) levels &= 0xffffffffu << uint(height % WATER_HEIGHTS_PER_BRICK);
        if (levels == 0u) continue;
        int surface = brick * WATER_HEIGHTS_PER_BRICK + findLSB(levels);
        return float(surface) / float(WATER_HEIGHT_STEPS) - origin.y;
    }
    return UNKNOWN_WATER_LEVEL;
}

float waterSurfaceSupport(vec3 position) {
    vec3 at = position + voxelOffset(cameraPosition);
    int height = int(round(at.y * float(WATER_HEIGHT_STEPS)));
    int word = height / WATER_HEIGHTS_PER_BRICK;
    if (height < 0 || word >= VOXEL_SIZE.y / VOXEL_BRICK_SIZE) return 0.0;
    uint bit = 1u << uint(height % WATER_HEIGHTS_PER_BRICK);
    ivec2 center = ivec2(floor(at.xz - 0.5));
    vec2 fraction = smoothstep(vec2(0.0), vec2(1.0), fract(at.xz - 0.5));
    float support = 0.0;
    for (int z = 0; z < 2; ++z) {
        for (int x = 0; x < 2; ++x) {
            ivec2 atColumn = center + ivec2(x, z);
            if (any(lessThan(atColumn, ivec2(0))) || any(greaterThanEqual(atColumn, VOXEL_SIZE.xz))) continue;
            uint levels = texelFetch(ivoryWaterSampler, ivec3(atColumn.x, word, atColumn.y), 0).r;
            if ((levels & bit) == 0u) continue;
            support += mix(1.0 - fraction.x, fraction.x, float(x)) * mix(1.0 - fraction.y, fraction.y, float(z));
        }
    }
    return support;
}

float advanceWaterDepth(float level, float predictedDepth, float skyLight, float seconds, bool reset) {
    // Keep following the same surface as it passes out of the voxel volume.
    if (level == UNKNOWN_WATER_LEVEL)
        return reset ? mix(52.0, 3.0, smoothstep(0.06, 0.80, skyLight)) : predictedDepth;
    float targetDepth = max(0.0, level);
    float blend = 1.0 - exp(-4.8 * clamp(seconds, 0.0, 0.10));
    return reset ? targetDepth : mix(predictedDepth, targetDepth, blend);
}

#endif
