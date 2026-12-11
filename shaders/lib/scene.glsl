
#ifndef IVORY_SCENE
#define IVORY_SCENE
#include "/lib/options.glsl"
#include "/lib/math.glsl"
#include "/lib/materials.glsl"
#include "/lib/lighting.glsl"
#include "/lib/water.glsl"
#include "/lib/rain_cover.glsl"

uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform sampler2D colortex2;
uniform sampler2D colortex3;
uniform sampler2D colortex4;
uniform sampler2D colortex6;
uniform sampler2D colortex9;
uniform sampler2D depthtex1;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferProjection;
uniform mat4 gbufferModelView;
uniform float wetness;
uniform ivec2 eyeBrightness;
uniform ivec2 eyeBrightnessSmooth;

#ifdef DISTANT_HORIZONS
uniform mat4 dhProjectionInverse;
uniform sampler2D dhDepthTex1;
#endif

struct Surface {
    vec3 position;
    vec3 normal;
    vec3 albedo;
    vec2 light;
    vec2 plantWindOffset;
    float emission;
    float ao;
    int material;
    bool valid;
    bool nearTerrain;
    bool fluidInterface;
};

vec3 plantRestPosition(Surface surface) {
    return surface.position - vec3(surface.plantWindOffset.x, 0.0, surface.plantWindOffset.y);
}

vec3 playerPosition(vec2 uv, float depth, mat4 inverseProjection) {
    return (gbufferModelViewInverse * vec4(viewPosition(uv, depth, inverseProjection), 1.0)).xyz;
}

vec3 receiverNormal(Surface surface) {
    vec3 normal = surface.normal;
    int material = surface.material;
    if (material != MAT_SOIL && material != MAT_STONE && material != MAT_WOOD && material != MAT_POLISHED)
        return normal;
    vec3 axes = abs(normal);
    if (axes.y > max(axes.x, axes.z)) return vec3(0.0, sign(normal.y), 0.0);
    return axes.x >= axes.z ? vec3(sign(normal.x), 0.0, 0.0) : vec3(0.0, 0.0, sign(normal.z));
}

vec3 viewDirection(vec2 uv) {
    return normalize(mat3(gbufferModelViewInverse) * viewPosition(uv, 0.995, gbufferProjectionInverse));
}

ivec2 geometryPixel(vec2 uv) {
    ivec2 size = textureSize(colortex0, 0);
    return clamp(ivec2(floor(uv * vec2(size))), ivec2(0), size - 1);
}

vec2 geometryUV(ivec2 pixel) {
    return (vec2(pixel) + 0.5) / vec2(textureSize(colortex0, 0));
}

float voxyOpaqueDepth(ivec2 pixel, float kind) {
    return kind >= 0.69 ? texelFetch(colortex6, pixel, 0).r : 0.0;
}

bool usesRecordedOpaqueDepth(float kind) {
    // Player skin geometry can be submitted after Iris copies depthtex1.
    return kind >= 0.69 || abs(kind - ENTITY_DEPTH_TAG) < 0.012;
}

float opaqueLinearDepth(ivec2 pixel, vec2 uv, float kind) {
    if (usesRecordedOpaqueDepth(kind)) {
        float depth = texelFetch(colortex6, pixel, 0).r;
        return depth > 0.0 ? depth : 1e6;
    }
#ifdef DISTANT_HORIZONS
    if (kind > 0.4 && kind < 0.6) {
        float depth = texture(dhDepthTex1, uv).r;
        return depth < 1.0 ? -viewPosition(uv, depth, dhProjectionInverse).z : 1e6;
    }
#endif
    float depth = texelFetch(depthtex1, pixel, 0).r;
    return depth < 1.0 ? -viewPosition(uv, depth, gbufferProjectionInverse).z : 1e6;
}

vec3 positionAtViewDepth(vec2 uv, float depth) {
    vec3 ray = viewPosition(uv, 0.995, gbufferProjectionInverse);
    return (gbufferModelViewInverse * vec4(ray * (depth / max(0.0001, -ray.z)), 1.0)).xyz;
}

Surface readOpaque(vec2 uv) {
    ivec2 pixel = geometryPixel(uv);
    vec2 sampleUV = geometryUV(pixel);
    vec4 albedo = texelFetch(colortex0, pixel, 0);
    vec4 attributes = texelFetch(colortex1, pixel, 0);
    vec4 light = texelFetch(colortex2, pixel, 0);
    Surface surface;
    surface.albedo = albedo.rgb;
    surface.light = light.xy;
    surface.material = int(attributes.w + 0.5);
    surface.emission = light.w;
    surface.nearTerrain = light.z < 0.12;
    bool windPlant = surface.nearTerrain && isWindPlant(surface.material);
    surface.normal = windPlant ? decodeNormal(attributes.xy) : normalOrUp(attributes.xyz);
    surface.plantWindOffset = windPlant ? decodePlantOffset(attributes.z) : vec2(0.0);
    surface.valid = albedo.a > 0.5;
    surface.ao = saturate((albedo.a - 0.51) / 0.49);
    surface.fluidInterface = false;
    if (usesRecordedOpaqueDepth(light.z)) {
        float depth = texelFetch(colortex6, pixel, 0).r;
        surface.valid = surface.valid && depth > 0.0;
        surface.position = positionAtViewDepth(sampleUV, depth);
        return surface;
    }
    float depth = texelFetch(depthtex1, pixel, 0).r;
#ifdef DISTANT_HORIZONS
    if (light.z > 0.4 && light.z < 0.6) {
        depth = texture(dhDepthTex1, sampleUV).r;
        surface.position = playerPosition(sampleUV, depth, dhProjectionInverse);
    } else
#endif
    {
        surface.position = playerPosition(sampleUV, depth, gbufferProjectionInverse);
    }
    if (depth >= 1.0) surface.valid = false;
    return surface;
}

int interfaceMaterial(float tag) {
    int material = int(abs(tag) + 0.5);
    if (tag <= -32.0) return material - 32;
    return material - (tag < 0.0 ? 1 : 0);
}

Surface readInterface(vec2 uv, Surface opaque) {
    Surface surface = opaque;
    ivec2 pixel = geometryPixel(uv);
    vec4 attributes = texelFetch(colortex4, pixel, 0);
    float materialTag = attributes.w;
    if (attributes.z <= 0.0) return surface;

    int material = interfaceMaterial(materialTag);
    bool isNear = materialTag >= 0.0;
    bool glass = isGlass(material);
    if (material != MAT_WATER && !glass) return surface;

    vec3 position = positionAtViewDepth(geometryUV(pixel), attributes.z);
    float tolerance = glass ? max(0.002, attributes.z * 0.000035) : 0.18;
    if (opaque.valid && length(position) > length(opaque.position) + tolerance) return surface;

    surface.position = position;
    if (glass) {
        decodeGlassSurface(attributes.xy, surface.albedo, surface.normal);
    } else {
        surface.normal = decodeNormal(attributes.xy);
        if (!isNear) surface.normal = waterNormal(position, surface.normal, cameraPosition, frameTimeCounter, rainStrength);
        surface.albedo = vec3(0.05, 0.09, 0.12);
    }
    // The sub-integer part leaves the material and LOD tags intact.
    surface.light.y = saturate(4.0 * fract(abs(materialTag)));
    surface.material = material;
    surface.emission = 0.0;
    surface.nearTerrain = isNear;
    surface.fluidInterface = true;
    surface.valid = true;
    return surface;
}

float skyLightAtEye() {
    return min(float(eyeBrightness.y), float(eyeBrightnessSmooth.y) + 30.0) / 240.0;
}

float atmosphericSunAccess(Surface boundary, Surface opaque) {
    float endSky = opaque.valid ? opaque.light.y : 1.0;
    if (boundary.fluidInterface) endSky = max(endSky, boundary.light.y);
    return sunlightAccess(max(skyLightAtEye(), endSky));
}

vec3 cameraFacingNormal(Surface surface) {
    return dot(surface.normal, -surface.position) < 0.0 ? -surface.normal : surface.normal;
}

float wetAmount(Surface surface) {
#ifdef RAIN_REFLECTIONS
    if (surface.material == MAT_STONE || surface.material == MAT_POLISHED
        || surface.material == MAT_SOIL || surface.material == MAT_DEFAULT) {
        float retainedRain = texelFetch(colortex9, ivec2(0), 0).g;
        float moisture = max(max(wetness, retainedRain), sqrt(saturate(rainStrength)) * 0.94);
        float wet = moisture * smoothstep(0.94, 1.0, surface.light.y)
                            * smoothstep(0.58, 0.97, surface.normal.y)
                            * (float(WETNESS_STRENGTH) * 0.01);
        return wet > 0.0 && !rainCovered(surface.position) ? wet : 0.0;
    }
#endif
    return 0.0;
}

float terrainRoughness(Surface surface, float wet, float puddle) {
    return mix(mix(roughnessFor(surface.material), 0.33, wet * 0.67), 0.075, puddle);
}

float puddleTerrain(vec2 p) {
    vec2 cell = floor(p);
    vec2 t = fract(p);
    vec2 blend = t * t * (3.0 - 2.0 * t);
    float a = waterCellHash(cell).x;
    float b = waterCellHash(cell + vec2(1.0, 0.0)).x;
    float c = waterCellHash(cell + vec2(0.0, 1.0)).x;
    float d = waterCellHash(cell + vec2(1.0, 1.0)).x;
    return mix(mix(a, b, blend.x), mix(c, d, blend.x), blend.y);
}

float puddleAmount(Surface surface, float wet) {
    if (PUDDLE_AMOUNT == 0 || wet < 0.06 || surface.normal.y < 0.90 || surface.material == MAT_WATER) return 0.0;
    vec2 p = surface.position.xz + cameraPosition.xz;
    float broad = puddleTerrain(p * 0.51);
    float rim = puddleTerrain(p * 1.38 + vec2(27.3, 14.1));
    float basin = broad * 0.79 + rim * 0.21;
    float porous = surface.material == MAT_SOIL ? 0.058 : 0.0;
    float threshold = mix(0.98, 0.60, smoothstep(0.11, 0.72, wet)) + porous
                    + 0.30 * (1.0 - float(PUDDLE_AMOUNT) * 0.01);
    return smoothstep(threshold - 0.054, threshold + 0.048, basin)
         * smoothstep(0.90, 0.98, surface.normal.y) * smoothstep(0.07, 0.43, wet);
}

float surfaceRoughness(Surface surface) {
    if (surface.material == MAT_WATER) {
        float distanceToWater = length(surface.position);
        float angle = abs(dot(normalize(surface.position), surface.normal));
        return 0.117 + 0.13 * smoothstep(12.0, 112.0, distanceToWater * (1.6 - angle))
                     + rainStrength * 0.072;
    }
    float wet = wetAmount(surface);
    float puddle = puddleAmount(surface, wet);
    return terrainRoughness(surface, wet, puddle);
}

vec3 reflectionNormal(Surface surface) {
    vec3 normal = cameraFacingNormal(surface);
    if (surface.material == MAT_WATER && abs(surface.normal.y) > 0.59) {
        float side = surface.position.y > 0.0 ? -1.0 : 1.0;
        vec3 flatNormal = vec3(0.0, side, 0.0);
        normal = surface.normal.y * side < 0.0 ? -surface.normal : surface.normal;
        float distanceToWater = length(surface.position);
        float grazing = 1.0 - smoothstep(0.035, 0.31, abs(surface.position.y) / max(0.01, distanceToWater));
        float nearDetail = 1.0 - smoothstep(6.0, 34.0, distanceToWater);
        float detail = waterDetailCoverage(distanceToWater, abs(surface.position.y) / max(0.01, distanceToWater), surface.nearTerrain);
        return normalize(mix(flatNormal, normal, detail * (1.0 - grazing * (0.95 - 0.55 * nearDetail))));
    }
    return normalOrUp(mix(normal, vec3(0.0, 1.0, 0.0), puddleAmount(surface, wetAmount(surface))));
}

vec3 reflectionDirection(Surface surface, vec3 normal) {
    vec3 incoming = normalize(surface.position);
    vec3 direction = reflect(incoming, normal);
    if (surface.material == MAT_WATER && abs(normal.y) > 0.59) {
        float side = sign(normal.y);
        vec3 planar = reflect(incoming, vec3(0.0, side, 0.0));
        direction = normalize(mix(planar, direction, smoothstep(-0.045, 0.035, direction.y * side)));
    }
    return direction;
}

bool acceptsReflection(Surface surface) {
#ifdef RT_REFLECTIONS
    return surface.valid
        && (surface.material == MAT_WATER || reflectivityFor(surface.material) + wetAmount(surface) > 0.11)
        && length(surface.position) < (surface.material == MAT_WATER ? 420.0 : 310.0);
#else
    return false;
#endif
}

vec4 reflectionGuide(Surface surface, vec3 normal, float tag) {
    float distanceToSurface = length(surface.position);
    if (surface.fluidInterface && isGlass(surface.material)) distanceToSurface += 512.0;
    return vec4(encodeNormal(normal), cameraPosition.y + surface.position.y, distanceToSurface * tag);
}

float reflectionGuideWeight(vec4 guide, Surface surface, vec3 normal, float expectedDistance) {
    float guideDepth = abs(guide.w);
    bool guideGlass = guideDepth >= 512.0;
    if (guideGlass != (surface.fluidInterface && isGlass(surface.material))) return 0.0;
    if (guideGlass) guideDepth -= 512.0;
    bool planar = surface.material == MAT_WATER && abs(normal.y) > 0.68;
    float agreement = pow(saturate(dot(normal, decodeNormal(guide.xy))), planar ? 18.0 : 28.0);
    float difference = abs(guideDepth - expectedDistance);
    if (planar) {
        float height = cameraPosition.y + surface.position.y;
        float level = 1.0 - smoothstep(0.035, 0.23, abs(guide.z - height));
        float angle = abs(surface.position.y) / max(length(surface.position), 0.01);
        float grazing = 1.0 - smoothstep(0.025, 0.22, angle);
        float footprint = 0.12 + expectedDistance * mix(0.012, 0.21, grazing);
        return agreement * level * exp(-difference / footprint);
    }
    return agreement * exp(-difference / (0.075 + expectedDistance * 0.017));
}

float reflectionCoverage(float distanceToSurface, bool water) {
    return water ? 1.0 - smoothstep(240.0, 420.0, distanceToSurface)
                 : 1.0 - smoothstep(172.0, 310.0, distanceToSurface);
}

float localLightingCoverage(float distanceToSurface) {
    return 1.0 - smoothstep(0.58, 0.86, distanceToSurface / float(TRACE_DISTANCE));
}

bool acceptsRays(Surface surface) {
    return surface.valid && surface.nearTerrain && length(surface.position) < float(TRACE_DISTANCE) * 0.86;
}

bool acceptsPlacedLight(Surface surface) {
    return surface.light.x > 0.052 && acceptsRays(surface);
}
#endif
