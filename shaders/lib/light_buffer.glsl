#include "/lib/scene.glsl"
#include "/lib/trace.glsl"
#include "/lib/handheld.glsl"

in vec2 screenUV;
/* RENDERTARGETS: 13,14 */
layout(location = 0) out vec4 outLocalLight;
layout(location = 1) out vec4 outOpaqueGuide;

void main() {
    Surface opaque = readOpaque(screenUV);
    bool placed = BLOCK_LIGHT_INTENSITY > 0 && acceptsPlacedLight(opaque);
    bool held = opaque.valid && hasHandheldLight(opaque);
    outLocalLight = vec4(0.0);
    outOpaqueGuide = vec4(0.0);
    if (!held && !placed) return;
    if (placed) outLocalLight = placedIrradiance(opaque);
    if (held) outLocalLight.rgb += handheldIrradiance(opaque);
    outOpaqueGuide = vec4(encodeNormal(receiverNormal(opaque)), length(opaque.position), float(opaque.material + 1));
}
