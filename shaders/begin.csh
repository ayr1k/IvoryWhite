
#version 430 compatibility
#include "/lib/voxel_data.glsl"
#define IVORY_UPDATE_SHADOW_GRID
#include "/lib/shadow_grid.glsl"

layout(local_size_x = 8, local_size_y = 4, local_size_z = 4) in;
const ivec3 workGroups = ivec3(16, 24, 32);
layout(r32ui) uniform writeonly uimage3D ivoryVoxelImage;
layout(r32ui) uniform writeonly uimage3D ivoryShapeImage;
layout(r32ui) uniform writeonly uimage3D ivoryWaterImage;
layout(r32ui) uniform writeonly uimage3D ivoryEmitterImage;
layout(r32ui) uniform writeonly uimage3D ivoryRainCoverImage;
layout(r32ui) uniform writeonly uimage2D ivorySolarGlassImage;
layout(rgba32f) uniform image2D ivoryShadowGridImage;
uniform mat4 shadowModelView;
uniform mat4 shadowProjection;
uniform vec3 cameraPosition;
uniform vec3 previousCameraPosition;
uniform int frameCounter;

void updateShadowGrid() {
    vec4 prior = imageLoad(ivoryShadowGridImage, ivec2(0));
    vec3 movement = cameraPosition - previousCameraPosition;
    float previousFrame = float((frameCounter - 1) & 8191);
    bool continuous = frameCounter > 1 && prior.w == 1.0 && prior.z == previousFrame
                   && dot(movement, movement) < 64.0;
    vec2 phase = continuous ? advanceShadowGrid(prior.xy, movement, shadowModelView, shadowProjection) : vec2(0.0);
    imageStore(ivoryShadowGridImage, ivec2(0), vec4(phase, float(frameCounter & 8191), 1.0));
}

void main() {
    ivec3 cell = ivec3(gl_GlobalInvocationID);
    imageStore(ivoryVoxelImage, cell, uvec4(0u));
    imageStore(ivoryShapeImage, cell, uvec4(0u));
    imageStore(ivoryEmitterImage, cell, uvec4(0u));
    if (cell.y < VOXEL_SIZE.y / VOXEL_BRICK_SIZE)
        imageStore(ivoryWaterImage, cell, uvec4(0u));
    if (cell.y < RAIN_HEIGHT_WORDS * 2) imageStore(ivoryRainCoverImage, cell, uvec4(0u));
    int index = cell.x + VOXEL_SIZE.x * (cell.y + VOXEL_SIZE.y * cell.z);
    int width = GLASS_PROJECTION_SIZE + 1;
    if (index < width * GLASS_PROJECTION_SIZE)
        imageStore(ivorySolarGlassImage, ivec2(index % width, index / width), uvec4(0u));
    if (all(equal(cell, ivec3(0)))) updateShadowGrid();
}
