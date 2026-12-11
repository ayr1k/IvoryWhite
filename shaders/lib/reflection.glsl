
#ifndef IVORY_REFLECTION
#define IVORY_REFLECTION
#include "/lib/light_sampling.glsl"

struct ScreenHit {
    vec3 radiance;
    float distance;
    float confidence;
};

const ScreenHit NO_SCREEN_HIT = ScreenHit(vec3(0), 0.0, 0.0);

vec2 clipUV(vec4 clip) {
    return clip.xy / clip.w * 0.5 + 0.5;
}

bool inView(vec2 uv) {
    return all(greaterThan(uv, vec2(0.003))) && all(lessThan(uv, vec2(0.997)));
}

float opaqueViewDepth(vec2 uv) {
    ivec2 pixel = geometryPixel(uv);
    return opaqueLinearDepth(pixel, geometryUV(pixel), texelFetch(colortex2, pixel, 0).z);
}

float screenExit(vec2 origin, vec2 delta) {
    vec2 lower = (vec2(0.003) - origin) / min(delta, vec2(-0.00001));
    vec2 upper = (vec2(0.997) - origin) / max(delta, vec2(0.00001));
    vec2 exit = mix(lower, upper, greaterThanEqual(delta, vec2(0.0)));
    return clamp(min(exit.x, exit.y), 0.0, 1.0);
}

float rayParameter(float screenParameter, vec2 distanceEnds, vec2 inverseW) {
    return mix(distanceEnds.x * inverseW.x, distanceEnds.y * inverseW.y, screenParameter)
         / mix(inverseW.x, inverseW.y, screenParameter);
}

ScreenHit reflectionSample(vec2 uv, vec3 origin, vec3 direction, float rayDistance, float pixelWidth,
                           bool water, bool submerged) {
    if (!inView(uv)) return NO_SCREEN_HIT;
    Surface hit = readOpaque(uv);
    if (!hit.valid) return NO_SCREEN_HIT;
    vec3 offset = hit.position - origin;
    float distanceHit = dot(offset, direction);
    float thickness = max(0.15, pixelWidth * (water ? 1.85 : 1.12)) + min(1.05, 0.013 * distanceHit);
    float facing = dot(hit.normal, -direction);
    float rayError = length(offset - direction * distanceHit);
    bool wrongSide = water && (submerged ? hit.position.y > origin.y + 0.29 : hit.position.y < origin.y - 0.26);
    bool leaves = isVegetation(hit.material);
    if (distanceHit < 0.31 || wrongSide || (!leaves && facing < -0.15)
        || rayError > thickness || abs(rayDistance - distanceHit) > 2.7 * thickness) return NO_SCREEN_HIT;

    vec3 light = sunDirection();
    float incidence = saturate(dot(hit.normal, light));
    float visibility = distantSunVisibility(hit.light.y);
    if (hit.nearTerrain) {
        if (isWindPlant(hit.material)) {
            float weight = solarShadowWeight();
            if (weight > 0.0) {
                float plantVisibility = luminance(filteredPlantShadow(plantRestPosition(hit), hit.light.y));
                visibility = mix(visibility, plantVisibility, weight);
            }
        } else if (incidence > 0.0) {
            visibility = shadowVisibility(hit.position, receiverNormal(hit));
        }
    }
    vec3 coloredVisibility = vec3(visibility);
    if (hit.nearTerrain && solarShadowWeight() > 0.0 && visibility > 0.003)
        coloredVisibility *= solarGlassTransmission(hit.position + hit.normal * 0.071, light, false);
    vec4 local = sampleLocalLight(uv, hit);
    vec3 ambient = ambientLight(hit.normal, hit.light) - 0.88 * vanillaBlockFill(hit.light.x) * local.a;
    vec3 radiance = hit.albedo * (ambient + local.rgb
                  + sunIrradiance() * coloredVisibility * (incidence * sunlightAccess(hit.light.y) / PI));
    if (leaves)
        radiance += foliageTransmission(hit.albedo, hit.normal, -direction, light, coloredVisibility, hit.light.y, hit.material);
    radiance += surfaceGlow(hit.material, hit.albedo, hit.emission);
    float edge = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
    float confidence = smoothstep(0.006, 0.072, edge)
                     * (1.0 - smoothstep(thickness * 0.39, thickness, rayError))
                     * mix(leaves ? 0.81 : 0.66, 1.0, smoothstep(-0.10, 0.26, facing));
    return ScreenHit(radiance, distanceHit, confidence);
}

ScreenHit screenReflection(vec3 origin, vec3 direction, bool water, bool submerged, int budget) {
    vec4 viewOrigin = gbufferModelView * vec4(origin, 1.0);
    vec4 viewRay = gbufferModelView * vec4(direction, 0.0);
    vec4 clipStart = gbufferProjection * viewOrigin;
    vec4 clipStep = gbufferProjection * viewRay;
    const float first = 0.22;
    float range = (water ? (submerged ? 310.0 : 510.0) : 175.0) * (float(SCREEN_REFLECTION_RANGE) * 0.01);
    float limit = range;
    if (clipStep.w < -0.00001) limit = min(limit, (clipStart.w - 0.12) / -clipStep.w);
    if (limit <= first) return NO_SCREEN_HIT;
    vec4 nearClip = clipStart + clipStep * first;
    if (nearClip.w <= 0.0) return NO_SCREEN_HIT;
    vec2 nearUV = clipUV(nearClip);
    if (!inView(nearUV)) return NO_SCREEN_HIT;
    vec4 farClip = clipStart + clipStep * limit;
    vec2 delta = clipUV(farClip) - nearUV;
    float endpoint = screenExit(nearUV, delta);
    vec2 distanceEnds = vec2(first, limit);
    vec2 inverseW = 1.0 / vec2(nearClip.w, farClip.w);
    vec2 viewSize = vec2(textureSize(depthtex1, 0));
    float pixels = length(delta * endpoint * viewSize);
    int count = water && !submerged ? budget : clamp(int(ceil(pixels * 0.6) + 5.0), 7, budget);
    float previous = 0.0;
    bool clear = -viewOrigin.z - viewRay.z * first < opaqueViewDepth(nearUV);

    for (int index = 1; index <= count; ++index) {
        float tail = 1.0 - float(index) / float(count);
        // Perspective puts the distant shoreline into a short screen interval.
        // Allocate more steps there and recover the ray distance through 1/w.
        float at = endpoint * (1.0 - tail * (0.45 + 0.55 * tail));
        float distanceAlong = rayParameter(at, distanceEnds, inverseW);
        vec2 uv = nearUV + delta * at;
        float difference = -viewOrigin.z - viewRay.z * distanceAlong - opaqueViewDepth(uv);
        if (difference < 0.0) {
            previous = at;
            clear = true;
            continue;
        }
        if (!clear) continue;
        clear = false;
        float low = previous;
        float high = at;
        for (int refine = 0; refine < 5; ++refine) {
            float mid = (low + high) * 0.5;
            float t = rayParameter(mid, distanceEnds, inverseW);
            float test = -viewOrigin.z - viewRay.z * t - opaqueViewDepth(nearUV + delta * mid);
            if (test >= 0.0) high = mid;
            else low = mid;
        }
        uv = nearUV + delta * high;
        float distanceHit = rayParameter(high, distanceEnds, inverseW);
        float rangeFade = 1.0;
#if SCREEN_REFLECTION_RANGE != 100
        rangeFade = 1.0 - smoothstep(range * 0.84, range, distanceHit);
#endif
        float projectionDepth = max(0.02, -viewOrigin.z - viewRay.z * distanceHit);
        float pixelWidth = 2.0 * projectionDepth / max(1.0, viewSize.y * abs(gbufferProjection[1][1]));
        ScreenHit center = reflectionSample(uv, origin, direction, distanceHit, pixelWidth, water, submerged);
        if (water && !submerged && distanceHit > 16.0) {
            // Resolve the width of the projected ray as well as its center.
            // A shallow line can otherwise fall between entire rows of depth.
            vec2 screenAxis = delta * viewSize;
            vec2 across = vec2(-screenAxis.y, screenAxis.x) / max(0.012, length(screenAxis));
            across *= mix(0.62, 1.18, smoothstep(18.0, 160.0, distanceHit)) / viewSize;
            ScreenHit left = reflectionSample(uv - across, origin, direction, distanceHit, pixelWidth, true, false);
            ScreenHit right = reflectionSample(uv + across, origin, direction, distanceHit, pixelWidth, true, false);
            float support = center.confidence * 0.58 + (left.confidence + right.confidence) * 0.21;
            if (support > 0.01) {
                vec3 average = center.radiance * (0.58 * center.confidence)
                    + (left.radiance * left.confidence + right.radiance * right.confidence) * 0.21;
                return ScreenHit(average / support, distanceHit, min(0.98, support * 1.20) * rangeFade);
            }
        }
        if (center.confidence > 0.01) {
            center.confidence *= rangeFade;
            return center;
        }
    }
    return NO_SCREEN_HIT;
}

#endif
