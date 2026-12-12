
#ifndef IVORY_LIGHTING
#define IVORY_LIGHTING
#include "/lib/materials.glsl"
#include "/lib/shadow_grid.glsl"

uniform vec3 sunPosition;
uniform vec3 fogColor;
uniform float rainStrength;
uniform float frameTimeCounter;
uniform vec3 cameraPosition;
uniform mat4 gbufferModelViewInverse;
uniform mat4 shadowModelView;
uniform mat4 shadowProjection;
uniform sampler2D shadowtex0;
uniform sampler2D shadowcolor0;

vec3 sunDirection() {
    return normalOrUp(mat3(gbufferModelViewInverse) * sunPosition);
}

float daylight() {
    return smoothstep(-0.26, 0.22, sunDirection().y);
}

float solarShadowWeight() {
    // Iris uses the moon for the shadow pass at night. Fade its influence
    // before crossing the horizon where that projection can change sides.
    return smoothstep(0.018, 0.19, sunDirection().y);
}

float sunlightAccess(float skyLight) {
    return smoothstep(0.015, 0.22, skyLight);
}

vec3 sunIrradiance() {
    float altitude = sunDirection().y;
    vec3 color = mix(vec3(3.7, 1.67, 0.56), vec3(3.8, 3.69, 3.29),
                     smoothstep(0.02, 0.54, altitude));
#if SUN_TEMPERATURE != 6000
    // Linear RGB ratios of Planckian whites relative to the original noon sun.
    // Keep the same luminance at every elevation, even during golden hour.
#if SUN_TEMPERATURE == 3200
    const vec3 gain = vec3(1.54173, 0.88572, 0.34188);
#elif SUN_TEMPERATURE == 3800
    const vec3 gain = vec3(1.35074, 0.93265, 0.50635);
#elif SUN_TEMPERATURE == 4500
    const vec3 gain = vec3(1.19535, 0.96638, 0.68545);
#elif SUN_TEMPERATURE == 5000
    const vec3 gain = vec3(1.11449, 0.98179, 0.80044);
#elif SUN_TEMPERATURE == 5500
    const vec3 gain = vec3(1.05092, 0.99250, 0.90510);
#elif SUN_TEMPERATURE == 6500
    const vec3 gain = vec3(0.95849, 1.00527, 1.08590);
#elif SUN_TEMPERATURE == 7000
    const vec3 gain = vec3(0.92415, 1.00897, 1.16364);
#elif SUN_TEMPERATURE == 7500
    const vec3 gain = vec3(0.89535, 1.01157, 1.23404);
#elif SUN_TEMPERATURE == 8000
    const vec3 gain = vec3(0.87091, 1.01337, 1.29788);
#else
    const vec3 gain = vec3(0.83182, 1.01539, 1.40867);
#endif
    vec3 tinted = color * gain;
    color = tinted * (luminance(color) / luminance(tinted));
#endif
    return color * smoothstep(-0.013, 0.20, altitude) * (1.0 - 0.85 * rainStrength)
         * (float(SUN_INTENSITY) * 0.01);
}

vec3 vanillaBlockFill(float level) {
    return vec3(1.0, 0.59, 0.30) * (0.48 * pow(level, 2.35)) * (float(BLOCK_LIGHT_INTENSITY) * 0.01);
}

vec3 ambientLight(vec3 normal, vec2 lightMap) {
    float daytime = daylight();
    float nightFill = float(NIGHT_AMBIENT) * 0.01;
    vec3 sky = mix(vec3(0.034, 0.063, 0.144) * nightFill, vec3(0.20, 0.28, 0.37), daytime);
    sky = mix(sky, vec3(luminance(sky)) * vec3(0.85, 0.96, 1.10), rainStrength * 0.7);
    float upward = 0.27 + 0.73 * saturate(normal.y * 0.5 + 0.5);
    float canopy = pow(lightMap.y, mix(1.50, 2.1, daytime));
    vec3 openFill = mix(vec3(0.015, 0.022, 0.037) * nightFill, vec3(0.005, 0.006, 0.008), daytime);
    vec3 lowLight = mix(vec3(0.0015, 0.0021, 0.0032), openFill, smoothstep(0.015, 0.43, lightMap.y));
    return lowLight + sky * upward * canopy + vanillaBlockFill(lightMap.x);
}

vec3 environmentRadiance(vec3 direction) {
    vec3 light = sunDirection();
    float height = saturate(direction.y);
    float day = daylight();
    vec3 zenith = mix(vec3(0.004, 0.012, 0.036), vec3(0.092, 0.243, 0.55), day);
    float twilight = 1.0 - smoothstep(0.0, 0.44, abs(light.y));
    vec3 horizon = mix(vec3(0.014, 0.033, 0.074), vec3(0.30, 0.43, 0.61), day);
    vec3 gold = mix(vec3(0.28, 0.095, 0.040), vec3(1.15, 0.53, 0.17), day);
    float towardsLight = 0.12 + 0.88 * pow(saturate(dot(direction, light)), 4.0);
    horizon = mix(horizon, gold, twilight * towardsLight * smoothstep(-0.27, -0.06, light.y) * (1.0 - rainStrength));
    vec3 atmosphere = mix(horizon, zenith, pow(height, 0.47));
    vec3 rainSky = mix(vec3(0.023, 0.031, 0.050), vec3(0.31, 0.37, 0.45), day);
    return mix(atmosphere, rainSky, rainStrength * 0.82);
}

vec4 volumeShadowOpacity(vec2 uv) {
    vec4 coverage = textureGather(shadowcolor0, uv, 2);
    vec4 entity = textureGather(shadowcolor0, uv, 1);
    return coverage * (1.0 - step(vec4(0.5), entity));
}

float shadowCompare(vec3 shadowCoord, vec2 pixelOffset, bool volume) {
    vec2 size = vec2(textureSize(shadowtex0, 0));
    vec2 uv = shadowCoord.xy + pixelOffset / size;
    vec2 f = fract(uv * size - 0.5);
    vec4 weights = vec4((1.0 - f.x) * f.y, f.x * f.y, f.x * (1.0 - f.y), (1.0 - f.x) * (1.0 - f.y));
    vec4 separation = vec4(shadowCoord.z) - textureGather(shadowtex0, uv, 0);
    float depthScale = max(1e-5, abs(shadowProjection[2][2]) * 0.5);
    vec4 lit = 1.0 - smoothstep(vec4(0.0), vec4((volume ? 0.23 : 0.095) * depthScale), separation);
    if (volume) return 1.0 - dot((1.0 - lit) * volumeShadowOpacity(uv), weights);
    return mix(1.0, dot(lit, weights), float(SHADOW_OPACITY) * 0.01);
}

float shadowCompare(vec3 shadowCoord, vec2 pixelOffset) {
    return shadowCompare(shadowCoord, pixelOffset, false);
}

vec3 shadowCoordinates(vec3 position) {
    vec4 clip = shadowProjection * shadowModelView * vec4(position, 1.0);
    clip.xy += shadowGridOffset() * clip.w;
    return (clip.xyz / clip.w) * 0.5 + 0.5;
}

#include "/lib/glass.glsl"

float shadowCoverage(vec3 coordinate, float distanceToSurface) {
    vec3 edge = min(coordinate, 1.0 - coordinate);
    float planar = smoothstep(0.012, 0.17, min(edge.x, edge.y));
    float depth = smoothstep(0.006, 0.11, edge.z);
    return planar * depth * (1.0 - smoothstep(67.0, 103.0, distanceToSurface));
}

float volumeShadowSample(vec3 coordinate, float distanceToSurface, float radius, float outside) {
    float coverage = shadowCoverage(coordinate, distanceToSurface);
    if (coverage <= 0.0) return outside;
    vec2 first = vec2(0.92, 0.39) * radius;
    vec2 second = vec2(-first.y, first.x);
    float visibility = shadowCompare(coordinate, vec2(0.0), true) * 0.32
        + 0.17 * (shadowCompare(coordinate, first, true) + shadowCompare(coordinate, -first, true)
                + shadowCompare(coordinate, second, true) + shadowCompare(coordinate, -second, true));
    return mix(outside, visibility, coverage);
}

float volumeShadowVisibility(vec3 position, float distanceToSurface, float radius, float outside) {
    return volumeShadowSample(shadowCoordinates(position), distanceToSurface, radius, outside);
}

float distantSunVisibility(float skyLight) {
    return mix(0.28, 1.0, smoothstep(0.24, 0.96, skyLight));
}

float shadowVisibility(vec3 position, vec3 normal) {
    vec3 coordinate = shadowCoordinates(position + normal * 0.055);
    float coverage = shadowCoverage(coordinate, length(position)) * solarShadowWeight();
    if (coverage <= 0.0) return 1.0;
    coordinate.z -= 0.00016;
    vec2 radius = vec2(0.9, 0.42) * (float(SHADOW_SOFTNESS) * 0.01);
    float visibility = shadowCompare(coordinate, vec2(0.0)) * 0.50;
    visibility += 0.25 * (shadowCompare(coordinate, radius) + shadowCompare(coordinate, -radius));
    return mix(1.0, visibility, coverage);
}

vec2 shadowDisk(int index, int count) {
    float angle = float(index) * 2.39996323;
    float radius = sqrt((float(index) + 0.5) / float(count));
    return vec2(cos(angle), sin(angle)) * radius;
}

vec2 shadowReceiverSlope(vec3 normal, vec2 texel) {
    vec3 lightNormal = mat3(shadowModelView) * normal;
    float alignment = abs(lightNormal.z);
    // At grazing incidence a projected plane has no useful depth gradient.
    // Let it approach zero continuously as the light crosses that plane.
    float reciprocal = sign(lightNormal.z) * smoothstep(0.035, 0.22, alignment) / max(0.15, alignment);
    vec2 projectionRatio = shadowProjection[2][2] / vec2(shadowProjection[0][0], shadowProjection[1][1]);
    return clamp(-lightNormal.xy * projectionRatio * texel * reciprocal, vec2(-0.00038), vec2(0.00038));
}

vec4 shadowFootprint(vec3 receiver, vec2 offset, vec2 slope, vec2 texel, out vec2 uv, out vec4 weights) {
    uv = receiver.xy + offset * texel;
    vec2 fraction = fract(uv / texel - 0.5);
    weights = vec4((1.0 - fraction.x) * fraction.y, fraction.x * fraction.y,
                   fraction.x * (1.0 - fraction.y), (1.0 - fraction.x) * (1.0 - fraction.y));
    // Gather orders the texels as upper left, upper right, lower right, lower left.
    float lowerLeft = receiver.z + dot(slope, offset - fraction);
    vec4 planeDepth = lowerLeft + vec4(slope.y, slope.x + slope.y, slope.x, 0.0);
    return planeDepth - textureGather(shadowtex0, uv, 0);
}

vec2 shadowBlockers(vec3 receiver, vec2 offset, vec2 slope, vec2 texel, float depthToBlocks) {
    vec2 uv;
    vec4 weights;
    vec4 separation = shadowFootprint(receiver, offset, slope, texel, uv, weights) * depthToBlocks;
    // Keep the penumbra radius tied to caster depth. Foliage coverage is
    // filtered for fog and does not rescale a surface's blocker search.
    vec4 occlusion = smoothstep(vec4(0.025), vec4(0.14), separation) * weights;
    return vec2(dot(clamp(separation, 0.0, 18.0), occlusion), dot(vec4(1.0), occlusion));
}

vec3 shadowTransmission(vec3 receiver, vec2 offset, vec2 slope, vec2 texel, vec2 leafDepthRange, bool plantReceiver) {
    vec2 uv;
    vec4 weights;
    vec4 separation = shadowFootprint(receiver, offset, slope, texel, uv, weights);
    float depthScale = max(1e-5, abs(shadowProjection[2][2]) * 0.5);
    vec4 foliageClass = textureGather(shadowcolor0, uv, 0);
    vec4 vegetation = step(vec4(0.30), foliageClass);
    vec4 start = leafDepthRange.x * vegetation;
    vec4 end = mix(vec4(0.12), vec4(leafDepthRange.y), vegetation);
    if (plantReceiver) {
        // Nearby crossed cards can be two faces of the same swaying plant.
        vec4 plant = 1.0 - step(vec4(0.025), abs(foliageClass - SHADOW_PLANT_CLASS));
        start = mix(start, vec4(1.23), plant);
        end = mix(end, vec4(2.15), plant);
    }
    vec4 occluded = smoothstep(start * depthScale, end * depthScale, separation) * weights
                  * (float(SHADOW_OPACITY) * 0.01);
    float visibility = 1.0 - dot(occluded, vec4(1.0));
    vec4 greenFoliage = step(vec4(0.8), foliageClass);
    float greenCoverage = dot(occluded, greenFoliage);
    float pinkCoverage = dot(occluded, vegetation * (1.0 - greenFoliage));
    return vec3(visibility) + vec3(0.11, 0.18, 0.070) * greenCoverage + vec3(0.15, 0.061, 0.097) * pinkCoverage;
}

vec3 shadowTransmission(vec3 receiver, vec2 offset, vec2 slope, vec2 texel, vec2 leafDepthRange) {
    return shadowTransmission(receiver, offset, slope, texel, leafDepthRange, false);
}

vec3 shadowTransmission(vec3 receiver, vec2 offset, vec2 slope, vec2 texel) {
    return shadowTransmission(receiver, offset, slope, texel, vec2(0.0, 0.12));
}

vec3 filteredPlantShadow(vec3 restPosition, float skyLight) {
    vec3 coordinate = shadowCoordinates(restPosition);
    float coverage = shadowCoverage(coordinate, length(restPosition));
    vec3 distant = vec3(distantSunVisibility(skyLight));
    if (coverage <= 0.0) return distant;

    vec2 size = vec2(textureSize(shadowtex0, 0));
    vec2 texel = 1.0 / size;
    vec2 texelsPerBlock = 0.5 * abs(vec2(shadowProjection[0][0], shadowProjection[1][1])) * size;
    vec2 radius = clamp(0.36 * texelsPerBlock, vec2(2.0), vec2(7.0)) * (float(SHADOW_SOFTNESS) * 0.01);
    vec2 slope = shadowReceiverSlope(vec3(0.0, 1.0, 0.0), texel);
    coordinate.z -= 0.055 * max(1e-5, abs(shadowProjection[2][2]) * 0.5);
    const int samples = 12;
    vec3 transmitted = vec3(0.0);
    for (int i = 0; i < samples; ++i) {
        vec2 tap = shadowDisk(i, samples) * radius;
        transmitted += shadowTransmission(coordinate, tap, slope, texel, vec2(0.03, 0.24), true);
    }
    return mix(distant, transmitted / float(samples), coverage);
}

vec3 filteredCanopyShadow(vec3 position, vec3 normal, float skyLight) {
    float reach = length(position);
    vec3 coordinate = shadowCoordinates(position);
    float coverage = shadowCoverage(coordinate, reach);
    vec3 distant = vec3(distantSunVisibility(skyLight));
    if (coverage <= 0.0) return distant;

    float backlit = 1.0 - smoothstep(-0.22, 0.30, dot(normal, sunDirection()));
    vec2 size = vec2(textureSize(shadowtex0, 0));
    vec2 texel = 1.0 / size;
    vec2 texelsPerBlock = 0.5 * abs(vec2(shadowProjection[0][0], shadowProjection[1][1])) * size;
    vec2 radius = clamp(texelsPerBlock * mix(0.33, 0.65, backlit), vec2(2.1), vec2(8.0))
                * (float(SHADOW_SOFTNESS) * 0.01);
    vec2 slope = shadowReceiverSlope(normal, texel);
    float depthScale = max(1e-5, abs(shadowProjection[2][2]) * 0.5);
    coordinate.z -= 0.05 * depthScale;
    // Nearby leaf layers soften self-occlusion. Stone and wood retain
    // their short depth comparison even through the underside of a crown.
    float nearLeaf = mix(0.085, 0.31, backlit);
    vec2 leafDepthRange = vec2(nearLeaf, nearLeaf + mix(0.26, 0.53, backlit));
    const int samples = 16;
    vec3 transmitted = vec3(0.0);
    for (int i = 0; i < samples; ++i) {
        vec2 tap = shadowDisk(i, samples) * radius;
        transmitted += shadowTransmission(coordinate, tap, slope, texel, leafDepthRange);
    }
    return mix(distant, transmitted / float(samples), coverage);
}

vec3 filteredShadow(vec3 position, vec3 normal, float skyLight, float waterDepth) {
    float distanceToSurface = length(position);
    float alignment = abs(dot(normal, sunDirection()));
    vec3 coordinate = shadowCoordinates(position + normal * mix(0.041, 0.012, alignment));
    float coverage = shadowCoverage(coordinate, distanceToSurface);
    vec3 distant = vec3(distantSunVisibility(skyLight));
    if (coverage <= 0.0) return distant;
    vec2 texel = 1.0 / vec2(textureSize(shadowtex0, 0));
    vec2 receiverSlope = shadowReceiverSlope(normal, texel);
    float depthScale = max(1e-5, abs(shadowProjection[2][2]) * 0.5);
    float depthToBlocks = 1.0 / depthScale;
    coordinate.z -= mix(0.045, 0.017, alignment) * depthScale;
    vec2 texelsPerBlock = 0.5 * abs(vec2(shadowProjection[0][0], shadowProjection[1][1])) / texel;
    vec2 spread = tan(radians(SUN_RADIUS)) * texelsPerBlock * (float(SHADOW_SOFTNESS) * 0.01);
    vec2 search = clamp(spread * 14.0, vec2(2.2), vec2(9.0));
    vec2 center = shadowBlockers(coordinate, vec2(0.0), receiverSlope, texel, depthToBlocks);
    vec2 blockers = center * 1.6;
    for (int index = 0; index < 8; ++index) {
        vec2 offset = shadowDisk(index, 8) * search;
        blockers += shadowBlockers(coordinate, offset, receiverSlope, texel, depthToBlocks);
    }
    float separation = blockers.x / max(0.65, blockers.y);
    // A blocker touching the receiver should dominate farther blockers nearby.
    float centerBlocker = center.x / max(0.001, center.y);
    float contact = center.y * smoothstep(0.028, 0.13, centerBlocker) * (1.0 - smoothstep(0.18, 0.64, centerBlocker));
    separation = mix(separation, min(separation, centerBlocker), contact);
    float footprint = mix(1.18, 2.32, smoothstep(12.0, 88.0, distanceToSurface));
    vec2 waterBlur = min(waterDepth * 0.021, 0.26) * texelsPerBlock;
    vec2 radius = min(vec2(11.0), sqrt(footprint * footprint + waterBlur * waterBlur
                                   + spread * spread * separation * separation));
#if SHADOW_RESOLUTION >= 3072
    const int samples = 16;
#else
    const int samples = 12;
#endif
    vec3 transmission = vec3(0.0);
    for (int index = 0; index < samples; ++index) {
        vec2 tap = shadowDisk(index, samples) * radius;
        transmission += shadowTransmission(coordinate, tap, receiverSlope, texel);
    }
    return mix(distant, transmission / float(samples), coverage);
}

vec3 filteredShadow(vec3 position, vec3 normal, float skyLight) {
    return filteredShadow(position, normal, skyLight, 0.0);
}

float canopyUnderside(int material, vec3 normal) {
    return isCanopy(material) ? smoothstep(0.06, 0.84, -normal.y) : 0.0;
}

vec3 foliageTransmission(vec3 albedo, vec3 normal, vec3 eye, vec3 light, vec3 visibility, float skyLight, int material) {
    float backlight = saturate((dot(-normal, light) + 0.16) / 1.16);
    float forward = 0.39 + 0.61 * pow(saturate(dot(-eye, light)), 3.0);
    float exposure = smoothstep(0.35, 0.97, skyLight);
    bool cherry = material == MAT_CHERRY_LEAVES;
    vec3 tint = cherry ? vec3(0.82, 0.47, 0.65) : vec3(0.74, 0.92, 0.53);
    float leafTransmission = mix(1.0, 0.45, canopyUnderside(material, normal));
    return sqrt(max(albedo, vec3(0.0))) * tint
         * sunIrradiance() * mix(visibility, vec3(0.027), 0.12)
         * (leafTransmission * backlight * forward * exposure * (cherry ? 0.29 : 0.43));
}

vec3 directSpecular(vec3 normal, vec3 eye, vec3 light, vec3 base, float roughness) {
    vec3 halfVector = normalOrUp(eye + light);
    float nv = max(0.001, dot(normal, eye));
    float nl = saturate(dot(normal, light));
    float nh = saturate(dot(normal, halfVector));
    float alpha = max(0.045, roughness * roughness);
    float denom = nh * nh * (alpha * alpha - 1.0) + 1.0;
    float distribution = alpha * alpha / (PI * denom * denom);
    float k = 0.125 * (roughness + 1.0) * (roughness + 1.0);
    float visibility = (nv * (1.0 - k) + k) * (nl * (1.0 - k) + k);
    return fresnelSchlick(base, dot(eye, halfVector)) * distribution * nl / max(0.004, 4.0 * visibility);
}
#endif
