
#version 430 compatibility
#include "/lib/options.glsl"
#include "/lib/math.glsl"
#include "/lib/materials.glsl"
#include "/lib/lighting.glsl"
#include "/lib/voxel_data.glsl"

layout(local_size_x = 4, local_size_y = 4, local_size_z = 4) in;
const ivec3 workGroups = ivec3(8, 6, 8);
layout(r32ui) uniform readonly uimage3D ivoryVoxelImage;
layout(r32ui) uniform writeonly uimage3D ivoryCoarseImage;
layout(r32ui) uniform readonly uimage3D ivoryEmitterImage;
layout(rgba32ui) uniform writeonly uimage3D ivoryEmitterBricksImage;
layout(r32ui) uniform coherent uimage2D ivorySolarGlassImage;
#ifdef RT_GI
layout(rgba16f) uniform writeonly image3D ivoryProbeImage;
#endif

void markSolarGlass(ivec3 cell) {
    vec3 position = vec3(cell) + 0.5 - voxelOffset(cameraPosition);
    vec2 at = shadowCoordinates(position).xy * float(GLASS_PROJECTION_SIZE);
    vec2 radius = abs(vec2(shadowProjection[0][0], shadowProjection[1][1]))
                * (0.46 * float(GLASS_PROJECTION_SIZE)) + 1.0;
    ivec2 from = max(ivec2(floor(at - radius)), ivec2(0));
    ivec2 to = min(ivec2(floor(at + radius)), ivec2(GLASS_PROJECTION_SIZE - 1));
    for (int y = from.y; y <= to.y; ++y)
        for (int x = from.x; x <= to.x; ++x)
            imageAtomicOr(ivorySolarGlassImage, ivec2(x, y), 1u);
    imageAtomicOr(ivorySolarGlassImage, GLASS_PRESENCE_TEXEL, 1u);
}

void main() {
    ivec3 brick = ivec3(gl_GlobalInvocationID);
    ivec3 origin = brick * VOXEL_BRICK_SIZE;
    uint occupied = 0u;
    uvec4 emitters = uvec4(0u);
#ifdef RT_GI
    vec3 irradiance = vec3(0.0);
    float skyStrength = mix(0.024, 0.54, daylight()) * (1.0 - 0.52 * rainStrength);
#endif
    for (int z = 0; z < VOXEL_BRICK_SIZE; ++z) {
        for (int y = 0; y < VOXEL_BRICK_SIZE; ++y) {
            for (int x = 0; x < VOXEL_BRICK_SIZE; ++x) {
                ivec3 cell = origin + ivec3(x, y, z);
                uint voxel = imageLoad(ivoryVoxelImage, cell).r;
                int material = voxelMaterial(voxel);
                if (voxel != 0u) occupied |= 1u;
                if (isGlass(material)) {
                    occupied |= BRICK_GLASS;
                    markSolarGlass(cell);
                }
                uint emitter = imageLoad(ivoryEmitterImage, cell).r;
                if (emitter != 0u) emitters[z] |= 1u << uint(x | (y << 2));
#ifdef RT_GI
                if (voxel != 0u && !isGlass(material)) {
                    vec3 albedo = terrainAlbedo(material, toLinear(voxelColor(voxel)));
                    vec2 light = voxelLight(voxel);
                    float sky = light.y * light.y * light.y;
                    vec3 localFill = emitter == 0u ? vanillaBlockFill(light.x) * 0.30 : vec3(0.0);
                    irradiance += albedo * (localFill + vec3(1.0, 0.89, 0.74) * (skyStrength * sky))
                               + min(vec3(1.2), surfaceGlow(material, albedo, voxelEmission(voxel)))
                                 * (float(BLOCK_LIGHT_INTENSITY) * 0.01);
                }
#endif
            }
        }
    }
    imageStore(ivoryCoarseImage, brick, uvec4(occupied));
    imageStore(ivoryEmitterBricksImage, brick, emitters);
#ifdef RT_GI
    const float cellCount = float(VOXEL_BRICK_SIZE * VOXEL_BRICK_SIZE * VOXEL_BRICK_SIZE);
    imageStore(ivoryProbeImage, brick, vec4(irradiance / cellCount, 1.0));
#endif
}
