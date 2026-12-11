#version 430 compatibility
#include "/lib/scene.glsl"
#include "/lib/atmosphere.glsl"

in vec2 screenUV;
/* RENDERTARGETS: 15 */
layout(location = 0) out vec4 outEnvironment;

void main() {
    float azimuth = (screenUV.x - 0.5) * (2.0 * PI);
    float elevation = (screenUV.y - 0.5) * PI;
    float radius = cos(elevation);
    vec3 direction = vec3(cos(azimuth) * radius, sin(elevation), sin(azimuth) * radius);
    vec3 sky = skyBase(direction, false);
    vec3 reflected = cloudSky(cameraPosition, direction, 12, false);
    outEnvironment = vec4(mix(sky, reflected, mix(0.46, 0.75, daylight())), 1.0);
}
