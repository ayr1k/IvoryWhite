
#include "/lib/scene.glsl"
#include "/lib/trace.glsl"
#include "/lib/atmosphere.glsl"
#include "/lib/underwater.glsl"
#include "/lib/reflection.glsl"

uniform sampler2D colortex7;
uniform sampler2D colortex8;
uniform int frameCounter;
uniform mat4 gbufferPreviousModelView;
uniform mat4 gbufferPreviousProjection;
uniform vec3 previousCameraPosition;

in vec2 screenUV;
/* RENDERTARGETS: 7,8 */
layout(location = 0) out vec4 outReflection;
layout(location = 1) out vec4 outHistory;

vec3 reflectedEnvironment(vec3 origin, vec3 direction) {
    if (direction.y > 0.028 && cameraPosition.y < CLOUD_BASE) {
        float travel = clamp((0.5 * (CLOUD_BASE + CLOUD_TOP) - cameraPosition.y - origin.y) / direction.y,
                             0.0, 1500.0);
        direction = normalOrUp(origin + direction * travel);
    }
    return environmentLookup(direction);
}

vec4 traceReflection(Surface surface) {
    vec3 normal = reflectionNormal(surface);
    vec3 direction = reflectionDirection(surface, normal);
    if (surface.material != MAT_WATER && dot(direction, normal) < 0.01) return vec4(0.0);
    vec3 origin = surface.position + normal * 0.082;
    bool water = surface.material == MAT_WATER;
    bool submerged = water && abs(normal.y) > 0.59 ? surface.position.y > 0.0 : immersionWeight() > 0.5;
    float distanceToSurface = length(surface.position);
    float waterDetail = water ? waterDetailCoverage(distanceToSurface,
        abs(surface.position.y) / max(0.01, distanceToSurface), surface.nearTerrain) : 1.0;
    Hit hit = Hit(0u, origin, vec3(0), 0.0);
    if (acceptsRays(surface)) hit = traceVoxel(origin, direction, float(TRACE_DISTANCE), TRACE_POROUS);
    if (water && (submerged ? hit.position.y > origin.y + 0.27 : hit.position.y < origin.y - 0.20)) hit.payload = 0u;
    float grazing = water ? 1.0 - smoothstep(0.035, 0.21, abs(surface.position.y) / max(0.01, distanceToSurface)) : 0.0;
    bool levelWater = water && !submerged && normal.y > 0.68;
    vec3 screenRay = direction;
    if (levelWater) {
        vec3 planar = reflect(normalize(surface.position), vec3(0.0, 1.0, 0.0));
        float roughnessFade = grazing * mix(0.45, 0.89, smoothstep(14.0, 115.0, distanceToSurface));
        screenRay = normalize(mix(direction, planar, roughnessFade));
    }
    float screenDetail = levelWater ? reflectionCoverage(distanceToSurface, true) : waterDetail;
    ScreenHit screen = screenDetail > 0.003
        ? screenReflection(origin, screenRay, water, submerged, levelWater ? 39 : 30) : NO_SCREEN_HIT;
    float worldDistance = length(hit.position - origin);
    float screenWeight = screenDetail * screen.confidence * (hit.payload == 0u ? 1.0
        : 1.0 - smoothstep(0.7, 4.2, screen.distance - worldDistance));
    float skyAccess = sunlightAccess(surface.light.y);
    float waterDepth = submerged ? max(0.0, waterDepthAtEye() - surface.position.y) : 0.0;
    bool glass = glassInRange();
    vec3 skyTint = glass ? glassPath(origin, direction, 96.0, true).rgb : vec3(1.0);
    vec3 screenTint = glass && screenWeight > 0.003 ? glassPath(origin, screenRay, min(96.0, screen.distance), true).rgb : vec3(1.0);
    vec3 skyReflection = (submerged ? underwaterAmbient(waterDepth) * 0.79 : reflectedEnvironment(origin, direction) * skyAccess) * skyTint;
    vec3 screened = screen.radiance * screenTint;
    vec3 screenColor = submerged ? waterPathRadiance(screened, screen.distance, waterDepth)
                                 : mix(screened, aerialPerspective(screened, direction, screen.distance), skyAccess);
    vec3 radiance = skyReflection;
    if (hit.payload != 0u) {
        vec3 tint = glass ? glassPath(origin, direction, worldDistance, true).rgb : vec3(1.0);
        vec3 surfaceColor = hitRadiance(hit) * tint;
        vec3 worldColor = submerged ? waterPathRadiance(surfaceColor, worldDistance, waterDepth)
                                    : mix(surfaceColor, aerialPerspective(surfaceColor, direction, worldDistance), skyAccess);
        float worldWeight = 1.0 - smoothstep(float(TRACE_DISTANCE) * 0.72, float(TRACE_DISTANCE), worldDistance);
        if (isCanopy(voxelMaterial(hit.payload))) worldWeight *= 0.79;
        worldWeight *= hit.opacity;
        radiance = mix(radiance, worldColor, worldWeight);
    }
    radiance = mix(radiance, screenColor, screenWeight);
    return vec4(min(radiance, vec3(9.0)), 1.0);
}

bool reprojectSurface(vec3 position, vec3 cameraDelta, out vec2 uv, out float distanceToEye) {
    vec4 view = gbufferPreviousModelView * vec4(position + cameraDelta, 1.0);
    vec4 clip = gbufferPreviousProjection * view;
    if (clip.w <= 0.0) return false;
    uv = clip.xy / clip.w * 0.5 + 0.5;
    distanceToEye = length(view.xyz);
    return inView(uv);
}

void accumulateReflection(Surface surface, vec3 normal, float tag, vec3 cameraDelta) {
    vec2 uv;
    float expectedDistance;
    if (!reprojectSurface(surface.position, cameraDelta, uv, expectedDistance)) return;
    bool water = surface.material == MAT_WATER;
    ivec2 size = textureSize(colortex8, 0);
    vec2 at = uv * vec2(size) - 0.5;
    ivec2 origin = ivec2(floor(at));
    vec2 f = fract(at);
    vec3 previous = vec3(0.0);
    float total = 0.0;
    for (int y = 0; y < 2; ++y) {
        for (int x = 0; x < 2; ++x) {
            ivec2 pixel = clamp(origin + ivec2(x, y), ivec2(0), size - 1);
            vec4 guide = texelFetch(colortex8, pixel, 0);
            if (guide.w * tag <= 0.0) continue;
            vec2 spatial = mix(1.0 - f, f, vec2(x, y));
            vec4 history = texelFetch(colortex7, pixel, 0);
            float weight = reflectionGuideWeight(guide, surface, normal, expectedDistance) * spatial.x * spatial.y * history.a;
            previous += history.rgb * weight;
            total += weight;
        }
    }
    if (total < 0.09) return;
    vec3 margin = water ? 0.09 + 0.36 * outReflection.rgb : vec3(0.60);
    vec3 limited = clamp(previous / total, max(vec3(0.0), outReflection.rgb - margin), outReflection.rgb + margin);
    float confidence = smoothstep(0.09, 0.75, total) * (1.0 - 0.70 * saturate(length(cameraDelta) * 2.1));
    float historyBlend = water ? mix(0.16, 0.43, smoothstep(6.0, 46.0, expectedDistance)) : 0.54;
    outReflection.rgb = mix(outReflection.rgb, limited, confidence * historyBlend);
}

void main() {
    Surface opaque = readOpaque(screenUV);
    Surface surface = readInterface(screenUV, opaque);
    outReflection = vec4(0.0);
    outHistory = vec4(0.0);
    if (!acceptsReflection(surface)) return;
#ifdef RT_REFLECTIONS
    outReflection = traceReflection(surface);
#endif

    float historyTag = surface.fluidInterface ? -1.0 : 1.0;
    vec3 specularNormal = reflectionNormal(surface);
    outHistory = reflectionGuide(surface, specularNormal, historyTag);
    vec3 cameraDelta = cameraPosition - previousCameraPosition;
    if (frameCounter <= 1 || dot(cameraDelta, cameraDelta) > 4.0) return;
    if (outReflection.a > 0.0 && (!surface.fluidInterface || surface.material == MAT_WATER))
        accumulateReflection(surface, specularNormal, historyTag, cameraDelta);
}
