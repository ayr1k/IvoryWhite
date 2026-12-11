
#include "/lib/math.glsl"
#include "/lib/options.glsl"
#include "/lib/materials.glsl"
#include "/lib/water.glsl"

uniform sampler2D gtexture;
uniform float frameTimeCounter;
uniform vec3 cameraPosition;
uniform float alphaTestRef;
uniform float rainStrength;
#ifdef IV_ENTITY
uniform vec4 entityColor;
#endif

in vec2 vertexUV;
in vec2 vertexLight;
in vec4 vertexColor;
in vec3 vertexNormal;
in vec3 vertexPosition;
in float vertexViewDepth;
flat in int vertexMaterial;
flat in float vertexEmission;

#if defined(IV_TERRAIN) && defined(IV_SOLID)
flat in vec2 vertexSpriteCenter;
flat in vec2 vertexSpriteRadius;
in vec2 vertexWindOffset;
#include "/lib/relief.glsl"

#include "/lib/foliage.glsl"

#ifdef VOLUMETRIC_FOLIAGE
flat in vec3 vertexLeafCell;
#endif
#endif

#if defined(IV_SKY)
void main() {
    // The sky is rendered in the HDR resolve, including the sun and clouds.
    discard;
}
#else
#if defined(IV_SURFACE)
/* RENDERTARGETS: 3,4 */
layout(location = 0) out vec4 outLayer;
layout(location = 1) out vec4 outSurface;
#elif defined(IV_OVERLAY)
/* RENDERTARGETS: 3 */
layout(location = 0) out vec4 outLayer;
#else
#ifdef IV_ENTITY_DEPTH
/* RENDERTARGETS: 0,1,2,6 */
layout(location = 3) out float outEntityDepth;
#else
/* RENDERTARGETS: 0,1,2 */
#endif
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outMaterial;
layout(location = 2) out vec4 outLight;
#endif

void main() {
#ifdef IV_BASIC
    vec4 sampleColor = vec4(1.0);
#else
    vec4 sampleColor = texture(gtexture, vertexUV);
#endif
    vec3 normal = normalOrUp(vertexNormal);
    int material = vertexMaterial;
    float alphaCutoff = max(0.0039, alphaTestRef);
    vec4 color = sampleColor * vertexColor;
    if (material == MAT_CHERRY_LEAVES) color.rgb = sampleColor.rgb;
    float ao = vertexColor.a;
#if defined(IV_TERRAIN) && defined(IV_SOLID)
    // Iris gives the vertex alpha channel to ambient occlusion with separateAo.
    color.a = sampleColor.a;
    vec2 uvX = dFdx(vertexUV);
    vec2 uvY = dFdy(vertexUV);
    vec3 posX = dFdx(vertexPosition);
    vec3 posY = dFdy(vertexPosition);
    if (isCanopy(material)) {
        vec3 cell = vec3(0.0);
#ifdef VOLUMETRIC_FOLIAGE
        cell = vertexLeafCell;
#endif
        float interior;
        vec4 coverage = canopyTexel(gtexture, sampleColor, vertexUV, uvX, uvY,
                                   vertexSpriteCenter, vertexSpriteRadius, cell, interior);
        vec3 tint = material == MAT_CHERRY_LEAVES ? vec3(1.0) : vertexColor.rgb;
        color = vec4(coverage.rgb * tint, coverage.a);
        ao *= 1.0 - 0.21 * interior;
        float footprint = max(length(uvX), length(uvY)) * float(max(textureSize(gtexture, 0).x, textureSize(gtexture, 0).y));
        alphaCutoff = mix(max(0.40, alphaCutoff), 0.25, smoothstep(0.7, 2.25, footprint));
    } else if (!isVegetation(material) && !isFlame(material) && sampleColor.a > 0.99) {
        vec4 filtered = atlasTexelCoverage(gtexture, sampleColor, vertexUV, uvX, uvY,
                                          vertexSpriteCenter, vertexSpriteRadius);
        filtered = atlasAnisotropic(gtexture, filtered, vertexUV, uvX, uvY, vertexSpriteCenter, vertexSpriteRadius);
        color.rgb = filtered.rgb * vertexColor.rgb;
    }
#endif
    if (color.a <= alphaCutoff) discard;
#ifdef IV_ENTITY
    color.rgb = mix(color.rgb, entityColor.rgb, saturate(entityColor.a));
#endif
    vec3 albedo = terrainAlbedo(material, toLinear(clamp(color.rgb, 0.0, 1.0)));
#if defined(IV_TERRAIN) && defined(IV_SOLID)
    if (MATERIAL_RELIEF > 0 && (material == MAT_STONE || material == MAT_POLISHED) && normal.y > -0.45) {
        float strength = (material == MAT_POLISHED ? 0.45 : 0.31) * (float(MATERIAL_RELIEF) * 0.01);
        normal = reliefNormal(normal, vertexUV, vertexPosition, vertexSpriteCenter, vertexSpriteRadius,
                              strength, uvX, uvY, posX, posY);
    }
#endif
    float emission = surfaceEmission(material, albedo, vertexEmission);
#ifdef IV_ENTITY
    emission = max(emission, 0.68 * saturate(entityColor.a));
#endif
#if defined(IV_SURFACE)
    if (material == MAT_WATER) {
        normal = waterNormal(vertexPosition, normal, cameraPosition, frameTimeCounter, rainStrength);
        albedo = mix(vec3(0.017, 0.076, 0.087), albedo, 0.18);
        color.a = 0.60;
    }
    vec3 light = vec3(0.22 + 0.68 * vertexLight.y)
               + vec3(0.67, 0.38, 0.18) * vertexLight.x;
    bool glass = isGlass(material);
    outLayer = vec4(albedo * light, color.a * (glass ? 0.68 : 1.0));
    vec2 encoded = glass ? encodeGlassSurface(color.rgb, normal) : encodeNormal(normal);
    outSurface = vec4(encoded, min(65000.0, vertexViewDepth), float(material) + 0.25 * vertexLight.y);
#elif defined(IV_OVERLAY)
    outLayer = vec4(albedo * (0.36 + 0.64 * max(vertexLight.x, vertexLight.y)), color.a);
#else
    outColor = vec4(albedo, 0.51 + 0.49 * ao);
    outMaterial = vec4(normal, float(material));
#if defined(IV_TERRAIN) && defined(IV_SOLID)
    if (isWindPlant(material))
        outMaterial.xyz = vec3(encodeNormal(normal), encodePlantOffset(vertexWindOffset));
#endif
#ifdef IV_HAND
    outLight = vec4(vertexLight, 0.25, emission);
#elif defined(IV_ENTITY_DEPTH)
    outLight = vec4(vertexLight, ENTITY_DEPTH_TAG, emission);
    outEntityDepth = vertexViewDepth;
#else
    outLight = vec4(vertexLight, 0.0, emission);
#endif
#endif
}
#endif
