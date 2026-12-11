
#include "/lib/math.glsl"
#include "/lib/materials.glsl"
#include "/lib/voxy_normal.glsl"

layout(location = 0) out vec4 ivoryTranslucent;
layout(location = 1) out vec4 ivoryTranslucentSurface;

void voxy_emitFragment(VoxyFragmentParameters fragment) {
    vec4 color = fragment.sampledColour * fragment.tinting;
    int material = materialId(int(fragment.customId));
    vec3 albedo = toLinear(clamp(color.rgb, 0.0, 1.0));
    float skyLight = saturate((fragment.lightMap.y * 16.0 - 0.5) / 15.0);
    bool water = material == MAT_WATER;
    if (water) albedo = mix(vec3(0.027, 0.086, 0.112), albedo, 0.15);
    bool glass = isGlass(material);
    ivoryTranslucent = vec4(albedo * (0.22 + 0.68 * skyLight), water ? 0.37 : color.a);
    float viewDepth = 1.0 / max(1e-7, gl_FragCoord.w);
    vec3 normal = voxyFaceNormal(fragment.face);
    vec2 encoded = glass ? encodeGlassSurface(color.rgb, normal) : encodeNormal(normal);
    ivoryTranslucentSurface = vec4(encoded,
                                   min(65000.0, viewDepth), -32.0 - float(material) - 0.25 * skyLight);
}
