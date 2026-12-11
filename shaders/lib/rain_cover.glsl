#ifndef IVORY_RAIN_COVER
#define IVORY_RAIN_COVER
#include "/lib/voxel_shapes.glsl"
#include "/lib/water_column.glsl"

uniform usampler3D ivoryRainCoverSampler;

bool rainCovered(vec3 position) {
    vec3 origin = position + vec3(0.0, 0.055, 0.0);
    vec3 at = origin + voxelOffset(cameraPosition);
    ivec3 cell = ivec3(floor(at));
    if (!insideVoxel(cell)) return false;
    int first = cell.y / 32;
    uint water = 0u;
    for (int word = first; word < RAIN_HEIGHT_WORDS; ++word) {
        uint mask = word == first ? 0xffffffffu << uint(cell.y % 32) : 0xffffffffu;
        uint solids = texelFetch(ivoryRainCoverSampler, ivec3(cell.x, word, cell.z), 0).r & mask;
        water |= texelFetch(ivoryRainCoverSampler, ivec3(cell.x, RAIN_HEIGHT_WORDS + word, cell.z), 0).r & mask;
        while (solids != 0u) {
            ivec3 roof = ivec3(cell.x, 32 * word + findLSB(solids), cell.z);
            solids &= solids - 1u;
            int shape = int(texelFetch(ivoryShapeSampler, roof, 0).r);
            if (shape == 0) return true;
            vec3 normal;
            float distanceToTop = float(roof.y) + 1.001 - at.y;
            float hit = hitVoxelShape(shape, at - vec3(roof), vec3(0,1,0), vec3(1e6,1,1e6), 0.0, distanceToTop, normal);
            if (hit < distanceToTop) return true;
        }
    }
    return water != 0u && waterColumnLevel(origin) != UNKNOWN_WATER_LEVEL;
}

#endif
