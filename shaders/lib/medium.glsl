
#include "/lib/scene.glsl"
#include "/lib/atmosphere.glsl"
#include "/lib/underwater.glsl"

in vec2 screenUV;
/* RENDERTARGETS: 10,11 */
layout(location = 0) out vec4 outSky;
layout(location = 1) out vec4 outScattering;

void main() {
    vec3 direction = viewDirection(geometryUV(geometryPixel(screenUV)));
    Surface opaque = readOpaque(screenUV);
    Surface boundary = readInterface(screenUV, opaque);
    float distanceToSurface = boundary.valid ? length(boundary.position) : 1900.0;
    float immersed = immersionWeight();
    CloudPath cloud = immersed > 0.997 ? CloudPath(vec3(0.0), 1.0)
        : integrateCloud(cameraPosition, direction, distanceToSurface, CLOUD_SAMPLES, true);
    outSky = vec4(cloud.light, cloud.transmission);
    float airDistance = airScatteringDistance(boundary, opaque);
    float waterDistance = 0.0;
    float waterLevel = UNKNOWN_WATER_LEVEL;
    float waterAccess = 0.0;
    if (immersed > 0.003) {
        waterLevel = waterDepthAtEye();
        float exitWeight;
        Surface waterBoundary = underwaterBoundary(boundary, opaque, direction, exitWeight);
        waterDistance = underwaterRayDistance(waterBoundary, opaque, exitWeight);
        waterAccess = underwaterSunAccess(waterBoundary, exitWeight);
    }
    float access = mix(atmosphericSunAccess(boundary, opaque), waterAccess, immersed);
    vec3 scatter = access > 0.0
        ? volumeRadiance(direction, airDistance, waterDistance, immersed, waterLevel) : vec3(0.0);
    outScattering = vec4(scatter,
                         mix(min(AIR_SHAFT_RANGE, airDistance), min(42.0, waterDistance), immersed));
}
