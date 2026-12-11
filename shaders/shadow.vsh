
#version 430 compatibility
#include "/lib/math.glsl"
#include "/lib/materials.glsl"
#include "/lib/voxel_data.glsl"
#include "/lib/wind.glsl"
#include "/lib/shadow_grid.glsl"
#include "/lib/emitter_data.glsl"

in vec2 mc_Entity;
in vec4 at_midBlock;
in vec2 mc_midTexCoord;

uniform mat4 shadowModelViewInverse;
uniform mat4 shadowModelView;
uniform sampler2D gtexture;
uniform int renderStage;
layout(r32ui) uniform coherent uimage3D ivoryVoxelImage;
layout(r32ui) uniform coherent uimage3D ivoryShapeImage;
layout(r32ui) uniform coherent uimage3D ivoryWaterImage;
layout(r32ui) uniform coherent uimage3D ivoryEmitterImage;
layout(r32ui) uniform coherent uimage3D ivoryRainCoverImage;

out vec2 shadowUV;
flat out vec2 shadowSpriteCenter;
flat out vec2 shadowSpriteRadius;
flat out int shadowMaterial;
#ifdef VOLUMETRIC_FOLIAGE
flat out vec3 shadowLeafCell;
#endif

uint placedEmitter(int material, int shape, float emission) {
    vec3 tint = vec3(1.0, 0.71, 0.43);
    float height = 0.5;
    float level = emission;
    if (material == MAT_LANTERN || material == MAT_SOUL_LANTERN) {
        level = max(level, material == MAT_LANTERN ? 15.0 : 10.0);
        tint = material == MAT_LANTERN ? vec3(1.0, 0.59, 0.27) : vec3(0.35, 0.72, 1.0);
        height = 0.38;
    } else if (material == MAT_WARM_LIGHT || material == MAT_COOL_LIGHT || material == MAT_RED_LIGHT
               || material == MAT_GLOWSTONE || isFlame(material)) {
        level = max(level, material == MAT_RED_LIGHT ? 7.0 : 10.0);
        if (material == MAT_GLOWSTONE || material == MAT_FIRE) level = max(15.0, level);
        tint = emitterTint(material, vec3(1.0));
        height = shape > 0 || isFlame(material) ? 0.71 : 0.5;
    } else if (material == MAT_LAVA || material == MAT_MAGMA || material == MAT_CRYING_OBSIDIAN) {
        float fallback = material == MAT_LAVA ? 15.0 : (material == MAT_MAGMA ? 3.0 : 10.0);
        level = max(level, fallback);
        tint = material == MAT_CRYING_OBSIDIAN ? vec3(0.65, 0.25, 1.0) : vec3(1.0, 0.38, 0.11);
        height = material == MAT_LAVA ? 0.84 : 0.5;
    }
    return level >= 1.0 ? encodeEmitter(level, tint, height) : 0u;
}

uint plantMask(vec2 center, vec2 radius) {
    vec2 pixels = 2.0 * radius * vec2(textureSize(gtexture, 0));
    if (min(pixels.x, pixels.y) < 2.0) return VOXEL_CARD;
    float mip = max(0.0, log2(min(pixels.x, pixels.y) * 0.25) - 0.45);
    uint mask = 0u;
    for (int y = 0; y < 4; ++y) {
        for (int x = 0; x < 4; ++x) {
            vec2 uv = center + radius * ((vec2(x, y) + 0.5) * 0.5 - 1.0);
            if (textureLod(gtexture, uv, mip).a >= 0.36) mask |= 1u << uint(y * 4 + x);
        }
    }
    return VOXEL_CARD | VOXEL_CARD_MASK | mask;
}

void main() {
    vec4 view = gl_ModelViewMatrix * gl_Vertex;
    gl_Position = gl_ProjectionMatrix * view;
    gl_Position.xy += shadowGridOffset() * gl_Position.w;
    shadowUV = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    shadowSpriteCenter = (gl_TextureMatrix[0] * vec4(mc_midTexCoord, 0.0, 1.0)).xy;
    shadowSpriteRadius = abs(shadowUV - shadowSpriteCenter);
    int blockId = int(mc_Entity.x);
    int shape = voxelShapeId(blockId);
    int material = materialId(blockId);
    shadowMaterial = material;

    vec3 position = (shadowModelViewInverse * view).xyz;
#ifdef VOLUMETRIC_FOLIAGE
    shadowLeafCell = floor(position + at_midBlock.xyz / 64.0 + cameraPosition);
#endif
    vec3 displacement = windOffset(position, material, blockId, at_midBlock.xyz / 64.0);
    gl_Position += gl_ProjectionMatrix * (shadowModelView * vec4(displacement, 0.0));
    vec3 gridOffset = voxelOffset(cameraPosition);
    vec3 center = position + at_midBlock.xyz / 64.0 + gridOffset;
    ivec3 cell = ivec3(floor(center));
    if (!insideVoxel(cell)) return;
    if (material == MAT_WATER && renderStage == MC_RENDER_STAGE_TERRAIN_TRANSLUCENT) {
        vec3 normal = mat3(shadowModelViewInverse) * gl_NormalMatrix * gl_Normal;
        if (normal.y > 0.70) {
            int height = int(round((position.y + gridOffset.y) * float(WATER_HEIGHT_STEPS)));
            int layer = height / WATER_HEIGHTS_PER_BRICK;
            if (height >= 0 && layer < VOXEL_SIZE.y / VOXEL_BRICK_SIZE) {
                uint bit = 1u << uint(height % WATER_HEIGHTS_PER_BRICK);
                imageAtomicOr(ivoryWaterImage, ivec3(cell.x, layer, cell.z), bit);
                int coverY = min(height / WATER_HEIGHT_STEPS, VOXEL_SIZE.y - 1);
                imageAtomicOr(ivoryRainCoverImage, ivec3(cell.x, RAIN_HEIGHT_WORDS + coverY / 32, cell.z),
                              1u << uint(coverY % 32));
            }
        }
        return;
    }
    bool terrain = renderStage == MC_RENDER_STAGE_TERRAIN_SOLID || renderStage == MC_RENDER_STAGE_TERRAIN_CUTOUT
                || renderStage == MC_RENDER_STAGE_TERRAIN_CUTOUT_MIPPED || renderStage == MC_RENDER_STAGE_TERRAIN_TRANSLUCENT;
    if (terrain) {
        uint emitter = placedEmitter(material, shape, at_midBlock.w);
        if (emitter != 0u) imageAtomicMax(ivoryEmitterImage, cell, emitter);
    }
    bool card = terrain && isCrossPlant(material);
    if (!terrain) return;
    bool glass = isGlass(material);
    bool fullBlock = (blockId >= 10000 && blockId <= 10025) || glass;
    if (!card && shape == 0 && (!fullBlock || (renderStage != MC_RENDER_STAGE_TERRAIN_SOLID && !isCanopy(material) && !glass))) return;
    if (material == MAT_WATER || material == MAT_PLANT || isFlame(material)
        || (material == MAT_THIN && shape == 0)) return;
    vec2 light = gl_MultiTexCoord1.xy / 240.0;
    vec3 color = textureLod(gtexture, shadowSpriteCenter, 0.0).rgb;
    if (material != MAT_CHERRY_LEAVES) color *= gl_Color.rgb;
    float emission = surfaceEmission(material, toLinear(color), at_midBlock.w / 15.0);
    if (material == MAT_LAVA) material = MAT_MAGMA;
    if (material == MAT_CRYING_OBSIDIAN) material = MAT_POLISHED;
    if (material == MAT_LANTERN || material == MAT_SOUL_LANTERN) {
        emission = max(emission, 0.47);
        material = material == MAT_LANTERN ? MAT_WARM_LIGHT : MAT_COOL_LIGHT;
    }
    if (card) {
        if (all(lessThan(shadowUV, shadowSpriteCenter)))
            imageAtomicOr(ivoryShapeImage, cell, plantMask(shadowSpriteCenter, shadowSpriteRadius));
        else imageAtomicOr(ivoryShapeImage, cell, VOXEL_CARD);
    }
    imageAtomicMax(ivoryVoxelImage, cell, encodeVoxel(color, material, emission, light));
    if (shape > 0) imageAtomicMax(ivoryShapeImage, cell, uint(shape));
    if (!card) imageAtomicOr(ivoryRainCoverImage, ivec3(cell.x, cell.y / 32, cell.z), 1u << uint(cell.y % 32));
}
