#ifndef IVORY_SHADOW_GRID
#define IVORY_SHADOW_GRID
#include "/lib/options.glsl"

const float SHADOW_TEXELS_PER_CLIP = 0.5 * float(SHADOW_RESOLUTION);

#ifdef IVORY_UPDATE_SHADOW_GRID
vec2 advanceShadowGrid(vec2 phase, vec3 eyeMovement, mat4 view, mat4 projection) {
    // Integrate camera translation in light space. Rotating daylight around an
    // absolute world origin would change the texel phase even at a fixed eye.
    vec2 movement = (projection * vec4(mat3(view) * eyeMovement, 0.0)).xy;
    vec2 next = phase + movement * SHADOW_TEXELS_PER_CLIP;
    return next - round(next);
}
#else
uniform sampler2D ivoryShadowGridSampler;

vec2 shadowGridOffset() {
    return texelFetch(ivoryShadowGridSampler, ivec2(0), 0).xy / SHADOW_TEXELS_PER_CLIP;
}
#endif

#endif
