
#include "/lib/math.glsl"
#include "/lib/materials.glsl"
#include "/lib/voxy_normal.glsl"

layout(location = 0) out vec4 ivoryAlbedo;
layout(location = 1) out vec4 ivoryMaterial;
layout(location = 2) out vec4 ivoryLight;
layout(location = 3) out float ivoryOpaqueDepth;

void voxy_emitFragment(VoxyFragmentParameters fragment) {
    int material = materialId(int(fragment.customId));
    vec3 tint = material == MAT_CHERRY_LEAVES ? vec3(1.0) : fragment.tinting.rgb;
    vec3 albedo = terrainAlbedo(material, toLinear(clamp(fragment.sampledColour.rgb * tint, 0.0, 1.0)));
    ivoryAlbedo = vec4(albedo, 1.0);
    ivoryMaterial = vec4(voxyFaceNormal(fragment.face), float(material));
    ivoryLight = vec4(clamp((fragment.lightMap * 16.0 - 0.5) / 15.0, 0.0, 1.0),
                      0.75, surfaceEmission(material, albedo, 0.0));
    // Capture the solid surface before Voxy's translucent depth pass.
    ivoryOpaqueDepth = 1.0 / max(1e-7, gl_FragCoord.w);
}
