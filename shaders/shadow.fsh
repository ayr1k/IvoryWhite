
#version 430 compatibility
#include "/lib/materials.glsl"
#include "/lib/foliage.glsl"

uniform sampler2D gtexture;
uniform int renderStage;
in vec2 shadowUV;
flat in vec2 shadowSpriteCenter;
flat in vec2 shadowSpriteRadius;
flat in int shadowMaterial;
#ifdef VOLUMETRIC_FOLIAGE
flat in vec3 shadowLeafCell;
#endif

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outShadow;

void main() {
    if (shadowMaterial == MAT_WATER || isGlass(shadowMaterial) || isFlame(shadowMaterial)) discard;
    vec4 texel = texture(gtexture, shadowUV);
    vec2 uvX = dFdx(shadowUV);
    vec2 uvY = dFdy(shadowUV);
    bool foliage = isVegetation(shadowMaterial);
    float coverage = 1.0;
    if (foliage) {
        float alpha;
        if (isCanopy(shadowMaterial)) {
            vec3 cell = vec3(0.0);
#ifdef VOLUMETRIC_FOLIAGE
            cell = shadowLeafCell;
#endif
            float interior;
            alpha = canopyTexel(gtexture, texel, shadowUV, uvX, uvY, shadowSpriteCenter, shadowSpriteRadius, cell, interior).a;
            coverage = smoothstep(0.12, 0.91, alpha);
        } else {
            alpha = atlasTexelCoverage(gtexture, texel, shadowUV, uvX, uvY, shadowSpriteCenter, shadowSpriteRadius).a;
            coverage = smoothstep(0.025, 0.86, alpha);
        }
        if (coverage <= 0.004) discard;
    } else if (texel.a < 0.12) {
        discard;
    }
    float leaf = foliage ? (shadowMaterial == MAT_CHERRY_LEAVES ? 0.58 : 1.0) : 0.0;
    if (isWindPlant(shadowMaterial)) leaf = SHADOW_PLANT_CLASS;
    bool entity = renderStage == MC_RENDER_STAGE_ENTITIES || renderStage == MC_RENDER_STAGE_HAND_SOLID
               || renderStage == MC_RENDER_STAGE_HAND_TRANSLUCENT;
    // Fog uses fractional coverage and its own entity flag. Surface shadow
    // filtering uses the depth produced by this cutout.
    outShadow = vec4(leaf, entity ? 1.0 : 0.0, coverage, 1.0);
}
