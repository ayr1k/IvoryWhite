
#ifndef IVORY_VOXEL_DATA
#define IVORY_VOXEL_DATA

const ivec3 VOXEL_SIZE = ivec3(128, 96, 128);
const ivec3 VOXEL_ORIGIN = VOXEL_SIZE / 2;
const int VOXEL_BRICK_SIZE = 4;
const int WATER_HEIGHT_STEPS = 8;
const int WATER_HEIGHTS_PER_BRICK = VOXEL_BRICK_SIZE * WATER_HEIGHT_STEPS;
const int RAIN_HEIGHT_WORDS = VOXEL_SIZE.y / 32;
const int GLASS_PROJECTION_SIZE = 128;
const ivec2 GLASS_PRESENCE_TEXEL = ivec2(GLASS_PROJECTION_SIZE, 0);
const uint BRICK_GLASS = 2u;
const float UNKNOWN_WATER_LEVEL = -10000.0;
const uint VOXEL_CARD = 0x80000000u;
const uint VOXEL_CARD_MASK = 0x40000000u;

vec3 voxelAnchor(vec3 camera) {
    return floor(camera / float(VOXEL_BRICK_SIZE)) * float(VOXEL_BRICK_SIZE);
}

vec3 voxelOffset(vec3 camera) {
    return camera - voxelAnchor(camera) + vec3(VOXEL_ORIGIN);
}

bool insideVoxel(ivec3 cell) {
    return all(greaterThanEqual(cell, ivec3(0))) && all(lessThan(cell, VOXEL_SIZE));
}

uint encodeVoxel(vec3 color, int material, float emission, vec2 light) {
    uvec3 rgb = uvec3(clamp(color, 0.0, 1.0) * 31.0 + 0.5);
    uvec2 levels = uvec2(clamp(light, 0.0, 1.0) * 15.0 + 0.5);
    uint emitted = uint(clamp(emission, 0.0, 1.0) * 15.0 + 0.5);
    uint payload = ((uint(material) & 16u) << 27u) | (emitted << 27u) | ((uint(material) & 15u) << 23u)
         | (levels.y << 19u) | (levels.x << 15u)
         | (rgb.r << 10u) | (rgb.g << 5u) | rgb.b;
    return max(payload, 1u);
}

int voxelMaterial(uint voxel) {
    return int(((voxel >> 23u) & 15u) | ((voxel >> 27u) & 16u));
}

vec3 voxelColor(uint voxel) {
    return vec3((voxel >> 10u) & 31u, (voxel >> 5u) & 31u, voxel & 31u) / 31.0;
}

vec2 voxelLight(uint voxel) {
    return vec2((voxel >> 15u) & 15u, (voxel >> 19u) & 15u) / 15.0;
}

float voxelEmission(uint voxel) {
    return float((voxel >> 27u) & 15u) / 15.0;
}
#endif
