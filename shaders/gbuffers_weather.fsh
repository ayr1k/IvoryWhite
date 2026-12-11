
#version 430 compatibility
#include "/lib/math.glsl"
#include "/lib/lighting.glsl"

uniform sampler2D gtexture;
in vec2 vertexUV;
in vec2 vertexLight;
in vec4 vertexColor;
in vec3 vertexPosition;

/* RENDERTARGETS: 12 */
layout(location = 0) out vec4 outPrecipitation;

void main() {
    // Preserve the game's biome-dependent rain and snow geometry, then light the
    // droplets like diffuse water and ice instead of compositing the atlas color.
    vec4 sprite = texture(gtexture, vertexUV);
    float distanceToEye = length(vertexPosition);
    float edge = 1.0 - smoothstep(12.0, 51.0, distanceToEye);
    float alpha = sprite.a * vertexColor.a * rainStrength * edge * (float(RAIN_VISIBILITY) * 0.01);
    if (alpha < 0.001) discard;
    float day = daylight();
    float brightness = luminance(toLinear(sprite.rgb * vertexColor.rgb));
    vec3 cloudLight = mix(vec3(0.047, 0.059, 0.076), vec3(0.32, 0.38, 0.46), day);
    float skyAccess = mix(0.43, 1.0, vertexLight.y);
    vec3 light = cloudLight * ((0.26 + brightness * 0.54) * skyAccess)
               + vec3(0.20, 0.106, 0.039) * pow(vertexLight.x, 3.0);
    outPrecipitation = vec4(light, alpha * mix(0.095, 0.235, day));
}
