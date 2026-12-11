
#include "/lib/math.glsl"
#include "/lib/materials.glsl"

flat in int lodMaterial;
in vec3 lodNormal;
in vec4 lodColor;
in vec2 lodLight;
in float lodViewDepth;

#ifdef IV_SURFACE
/* RENDERTARGETS: 3,4 */
layout(location = 0) out vec4 outLayer;
layout(location = 1) out vec4 outSurface;
#else
/* RENDERTARGETS: 0,1,2 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outMaterial;
layout(location = 2) out vec4 outLight;
#endif

int selectMaterial() {
#ifdef DH_BLOCK_LEAVES
    if (lodMaterial == DH_BLOCK_LEAVES) return MAT_LEAVES;
    if (lodMaterial == DH_BLOCK_STONE) return MAT_STONE;
    if (lodMaterial == DH_BLOCK_WOOD) return MAT_WOOD;
    if (lodMaterial == DH_BLOCK_METAL) return MAT_METAL;
    if (lodMaterial == DH_BLOCK_WATER) return MAT_WATER;
    if (lodMaterial == DH_BLOCK_LAVA) return MAT_LAVA;
#endif
    return MAT_DEFAULT;
}

void main() {
    vec4 color = lodColor;
#ifdef DISTANT_HORIZONS_TEXTURES
    if (dh_hasTexture()) {
        vec4 texel = dh_sampleTexture();
        color.rgb = mix(color.rgb, clamp(color.rgb * texel.rgb * 2.0, 0.0, 1.0), texel.a);
    }
#endif
    vec3 albedo = toLinear(color.rgb);
    vec3 normal = normalOrUp(lodNormal);
    int material = selectMaterial();
#ifdef IV_SURFACE
    bool water = material == MAT_WATER;
    vec3 tint = water ? mix(vec3(0.027, 0.086, 0.112), albedo, 0.15) : albedo;
    outLayer = vec4(tint * (0.22 + 0.68 * lodLight.y), water ? 0.37 : color.a);
    outSurface = vec4(encodeNormal(normal), min(65000.0, lodViewDepth), -1.0 - float(material) - 0.25 * lodLight.y);
#else
    outColor = vec4(albedo, 1.0);
    outMaterial = vec4(normal, float(material));
    outLight = vec4(lodLight, 0.5, surfaceEmission(material, albedo, 0.0));
#endif
}
