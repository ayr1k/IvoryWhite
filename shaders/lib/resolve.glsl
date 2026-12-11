
#include "/lib/scene.glsl"
#include "/lib/atmosphere.glsl"
#include "/lib/underwater.glsl"
#include "/lib/indirect.glsl"
#include "/lib/light_sampling.glsl"

uniform sampler2D colortex7;
uniform sampler2D colortex8;
uniform sampler2D colortex10;
uniform sampler2D colortex11;
uniform sampler2D colortex12;

in vec2 screenUV;
/* RENDERTARGETS: 5 */
layout(location = 0) out vec4 outScene;

vec4 filteredReflection(Surface surface) {
    if (!acceptsReflection(surface)) return vec4(0.0);
    bool waterReflection = surface.material == MAT_WATER;

    ivec2 size = textureSize(colortex8, 0);
    vec2 position = screenUV * vec2(size) - 0.5;
    ivec2 origin = ivec2(floor(position));
    vec2 f = fract(position);
    float distanceToSurface = length(surface.position);
    vec3 specularNormal = reflectionNormal(surface);
    float kind = surface.fluidInterface ? -1.0 : 1.0;
    float reflectWeight = 0.0;
    vec3 specular = vec3(0.0);
    for (int y = 0; y < 2; ++y) {
        for (int x = 0; x < 2; ++x) {
            ivec2 pixel = clamp(origin + ivec2(x, y), ivec2(0), size - 1);
            float spatial = mix(1.0 - f.x, f.x, float(x)) * mix(1.0 - f.y, f.y, float(y));
            vec4 guide = texelFetch(colortex8, pixel, 0);
            if (guide.w * kind > 0.0) {
                vec4 ray = texelFetch(colortex7, pixel, 0);
                float weight = spatial * reflectionGuideWeight(guide, surface, specularNormal, distanceToSurface) * ray.a;
                specular += ray.rgb * weight;
                reflectWeight += weight;
            }
        }
    }
    if (reflectWeight > 0.004)
        return vec4(specular / reflectWeight, smoothstep(0.004, waterReflection ? 0.14 : 0.26, reflectWeight)
                  * reflectionCoverage(distanceToSurface, waterReflection));
    return vec4(0.0);
}

vec3 skySample(vec3 direction) {
    return skyBase(direction, true);
}

vec3 scatteringSample(vec3 direction, float airDistance, float waterDistance, float immersed, float waterLevel) {
#ifdef VOLUMETRIC_LIGHT
    ivec2 size = textureSize(colortex11, 0);
    vec2 position = screenUV * vec2(size) - 0.5;
    ivec2 origin = ivec2(floor(position));
    vec2 f = fract(position);
    float distanceClamped = mix(min(AIR_SHAFT_RANGE, airDistance), min(42.0, waterDistance), immersed);
    vec3 radiance = vec3(0.0);
    float total = 0.0;
    for (int y = 0; y < 2; ++y) {
        for (int x = 0; x < 2; ++x) {
            vec4 scatter = texelFetch(colortex11, clamp(origin + ivec2(x, y), ivec2(0), size - 1), 0);
            float spatial = mix(1.0 - f.x, f.x, float(x)) * mix(1.0 - f.y, f.y, float(y));
            float mismatch = abs(scatter.a - distanceClamped);
            float tolerance = 0.24 + distanceClamped * 0.023;
            float weight = spatial * (1.0 - smoothstep(tolerance * 0.26, tolerance, mismatch));
            radiance += scatter.rgb * weight;
            total += weight;
        }
    }
    // Near a silhouette a neighbouring ray may see through a gap that is
    // hidden at this pixel. Use the full-resolution ray there.
    float confidence = smoothstep(0.23, 0.88, total);
    if (confidence >= 1.0) return radiance / total;
    vec3 exact = volumeRadiance(direction, airDistance, waterDistance, immersed, waterLevel);
    return mix(exact, radiance / max(total, 0.001), confidence);
#else
    return vec3(0.0);
#endif
}

vec3 opaqueSunVisibility(Surface surface, vec3 geometric, vec3 light, float depth) {
    float skyAccess = sunlightAccess(surface.light.y);
    if (skyAccess <= 0.0) return vec3(0.0);
    vec3 distant = vec3(distantSunVisibility(surface.light.y));
    float facing = (isVegetation(surface.material) ? 1.0 : smoothstep(0.012, 0.16, dot(geometric, light))) * solarShadowWeight();
    if (!surface.nearTerrain || facing <= 0.0) return distant * skyAccess;
    vec3 visibility;
    if (isWindPlant(surface.material))
        visibility = filteredPlantShadow(plantRestPosition(surface), surface.light.y);
    else if (isCanopy(surface.material))
        visibility = filteredCanopyShadow(surface.position, geometric, surface.light.y);
    else
        visibility = filteredShadow(surface.position, geometric, surface.light.y, depth);
    return mix(distant, visibility, facing) * skyAccess;
}

vec3 shadeOpaque(Surface surface, vec4 reflection, vec4 localLight, float immersed, float waterLevel) {
    vec3 normal = surface.normal;
    vec3 geometric = receiverNormal(surface);
    vec3 eye = normalize(-surface.position);
    float depth = waterLevel - surface.position.y;
    float submerged = immersed * smoothstep(-0.08, 0.22, depth);
    vec3 refracted = waterSunDirection();
    vec3 light = normalOrUp(mix(sunDirection(), refracted, submerged));
    bool foliage = isVegetation(surface.material);
    bool cherry = surface.material == MAT_CHERRY_LEAVES;
    float nl = saturate(dot(normal, light)) * smoothstep(0.0, 0.10, dot(geometric, light));
    vec3 shadow = opaqueSunVisibility(surface, geometric, light, max(0.0, depth) * submerged);
    float wet = submerged > 0.003 ? 0.0 : wetAmount(surface);
    float puddle = puddleAmount(surface, wet);
    float roughness = terrainRoughness(surface, wet, puddle);
    roughness = min(1.0, sqrt(roughness * roughness + 0.40 * length(normal - geometric)));
    vec3 specNormal = normalOrUp(mix(normal, vec3(0.0, 1.0, 0.0), puddle));
    vec3 base = mix(fresnelBase(surface.material, surface.albedo), vec3(0.028), puddle);
    vec3 fresnel = fresnelSchlick(base, dot(specNormal, eye));
    vec3 albedo = surface.albedo * (1.0 - wet * 0.095 - puddle * 0.51);
    float metal = surface.material == MAT_METAL ? 0.88 : (surface.material == MAT_FADED_METAL ? 0.50 : 0.0);
    vec3 sunTint = vec3(1.0);
    float solar = solarShadowWeight();
    vec3 origin = surface.position + geometric * 0.065;
    if (submerged > 0.003) origin += refracted * (max(0.0, depth) / max(0.24, refracted.y));
    if (surface.nearTerrain && solar > 0.0 && luminance(shadow) > 0.003)
        sunTint = mix(vec3(1.0), solarGlassTransmission(origin, sunDirection(), true), solar);
    vec3 direct = sunIrradiance() * shadow * sunTint * (cherry ? 0.83 : 1.0);
    vec3 overheadTransmission = vec3(1.0);
    if (submerged > 0.003) {
        vec3 incident = vec3(0.0);
        if ((nl > 0.0 || foliage) && max(direct.r, direct.g) > 0.001)
            incident = waterIncident(surface.position, waterLevel, refracted,
                                     dot(geometric, refracted), luminance(shadow));
        direct *= mix(vec3(1.0), incident, submerged);
        overheadTransmission = mix(vec3(1.0), waterSkylightTransmission(depth), submerged);
    }
    float contact = mix(0.43, 1.0, surface.ao);
    vec3 ambient = ambientLight(normal, surface.light);
    vec3 local = ambientLight(normal, vec2(surface.light.x, 0.0));
    vec3 duplicatedBlockFill = vanillaBlockFill(surface.light.x) * (0.88 * localLight.a);
    ambient -= duplicatedBlockFill;
    local -= duplicatedBlockFill;
    vec3 skylightTint = vec3(1.0);
    if (surface.nearTerrain && surface.light.y > 0.03 && glassInRange())
        skylightTint = mix(vec3(1.0), glassPath(origin, vec3(0,1,0), 65.0, false).rgb, 0.68);
    float openSky = smoothstep(0.27, 0.97, surface.light.y);
    float sunVisibility = smoothstep(0.10, 0.89, luminance(shadow));
    float backlitCanopy = isCanopy(surface.material) ? 1.0 - smoothstep(-0.05, 0.32, dot(geometric, light)) : 0.0;
    float ambientVisibility = mix(sunVisibility, openSky * 0.75, backlitCanopy * 0.82);
    if (isWindPlant(surface.material)) ambientVisibility = mix(ambientVisibility, openSky * 0.75, 0.55);
    float skyContact = mix(mix(0.45, 0.78, openSky), 1.0, ambientVisibility);
    float underside = canopyUnderside(surface.material, normal);
    ambient = local + (ambient - local) * overheadTransmission * skylightTint
            * mix(1.0, skyContact, daylight()) * mix(1.0, 0.80, underside);
    float bounceVisibility = mix(1.0, mix(0.70, 1.0, ambientVisibility), daylight());
    vec3 indirect = ambient * mix(0.52, 1.0, contact)
                  + diffuseBounce(surface, geometric) * mix(0.49, 1.0, surface.ao)
                    * overheadTransmission * skylightTint * bounceVisibility * (1.0 - 0.34 * localLight.a);
    vec3 result = albedo * (direct * (nl / PI) + indirect + localLight.rgb) * (1.0 - metal);
    result += min(directSpecular(specNormal, eye, light, base, roughness), vec3(5.0))
            * direct * smoothstep(0.0, 0.10, dot(geometric, light));
    if (foliage) {
        result += foliageTransmission(albedo, normal, eye, light, shadow, surface.light.y, surface.material)
                * overheadTransmission * sunTint;
        vec3 reflectedDirection = reflect(-eye, normal);
        vec3 glossySky = environmentRadiance(reflectedDirection) * skylightTint;
        float grazing = pow(1.0 - saturate(dot(normal, eye)), 3.0);
        float exposure = surface.light.y * surface.light.y * contact;
        vec3 leafSpecular = mix(vec3(0.028), sqrt(albedo) * 0.15, 0.27);
        float belowCrown = mix(0.19, 0.37, smoothstep(-0.16, 0.34, reflectedDirection.y));
        vec3 leafSheen = glossySky * (leafSpecular + 0.088 * grazing) * exposure
                       * (cherry ? 0.37 : 1.0) * mix(1.0, belowCrown, underside);
        result += leafSheen * mix(0.32, 1.0, max(ambientVisibility, 0.48 * openSky));
    }
    if (reflectivityFor(surface.material) + wet > 0.05) {
        vec3 reflected = reflection.rgb;
        if (reflection.a < 0.995)
            reflected = mix(skyBase(reflect(-eye, specNormal), false) * sunlightAccess(surface.light.y), reflected, reflection.a);
        float strength = max(reflectivityFor(surface.material), mix(wet * 0.27, 1.26, puddle))
                       * (1.0 - 0.45 * roughness);
        result += reflected * fresnel * strength;
    }
    result += surfaceGlow(surface.material, surface.albedo, surface.emission);
    return result;
}

vec3 interfaceFresnel(Surface surface, float incidence) {
    if (surface.material == MAT_WATER) {
        float reflection = waterFresnel(incidence, 1.0 / 1.333);
        return vec3(saturate(reflection * (float(WATER_REFLECTION_STRENGTH) * 0.01)));
    }
    vec3 base = fresnelBase(surface.material, surface.albedo);
    // Keep specular energy bounded on the narrow faces of stained panes.
    float grazing = isGlass(surface.material) ? 0.52 : 1.0;
    return mix(base, fresnelSchlick(base, incidence), grazing);
}

vec3 interfaceRadiance(Surface surface, vec4 reflection) {
    vec3 mirrorNormal = reflectionNormal(surface);
    bool water = surface.material == MAT_WATER;
    float skyAccess = sunlightAccess(surface.light.y);
    vec3 normal = water ? mirrorNormal : cameraFacingNormal(surface);
    vec3 eye = normalize(-surface.position);
    vec3 reflected = reflection.rgb;
    if (reflection.a < 0.995)
        reflected = mix(environmentLookup(reflectionDirection(surface, mirrorNormal)) * skyAccess, reflected, reflection.a);
    vec3 base = fresnelBase(surface.material, surface.albedo);
    vec3 shadow = vec3(surface.nearTerrain ? shadowVisibility(surface.position, normal) : 1.0);
    if (surface.nearTerrain && solarShadowWeight() > 0.0 && max(shadow.r, max(shadow.g, shadow.b)) > 0.003)
        shadow *= mix(vec3(1.0), solarGlassTransmission(surface.position + normal * 0.064, sunDirection(), false), solarShadowWeight());
    float roughness = surfaceRoughness(surface);
    if (water) {
        float farGlint = smoothstep(14.0, 86.0, length(surface.position));
        roughness = min(1.0, roughness + 0.043 + 0.12 * farGlint);
    }
    vec3 specular = directSpecular(normal, eye, sunDirection(), base, roughness);
    vec3 glow = vec3(0.0);
    float moonWeight = 1.0 - smoothstep(0.04, 0.53, daylight());
    if (water && normal.y > 0.35 && moonWeight > 0.0) {
        vec3 moon = moonDirection();
        float moonAbove = smoothstep(0.015, 0.12, moon.y);
        vec3 glint = directSpecular(normal, eye, moon, base, max(0.26, roughness));
        glow = min(glint, vec3(1.5)) * vec3(0.11, 0.155, 0.23)
             * moonWeight * moonAbove * moonIllumination() * (1.0 - rainStrength)
             * smoothstep(0.35, 0.65, normal.y);
    }
    vec3 fresnel = interfaceFresnel(surface, dot(normal, eye));
    vec3 glints = min(specular, vec3(water ? 1.8 : 3.2)) * (sunIrradiance() * shadow * skyAccess) + glow * skyAccess;
    return reflected * fresnel + glints * (water ? float(WATER_REFLECTION_STRENGTH) * 0.01 : 1.0);
}

vec3 waterDiffuse(Surface water, Surface bottom, vec3 direction, vec4 localLight) {
    vec3 scattering = mix(vec3(0.003, 0.007, 0.014), vec3(0.011, 0.045, 0.070), daylight());
    scattering *= (0.54 + 0.46 * (1.0 - rainStrength)) * mix(0.04, 1.0, sunlightAccess(water.light.y));
    if (!bottom.valid) return scattering;

    vec3 normal = cameraFacingNormal(water);
    vec3 plane = vec3(0.0, 1.0, 0.0);
    vec3 flatRay = refract(direction, plane, 1.0 / 1.333);
    float thickness = water.position.y - bottom.position.y;
    float path = length(bottom.position - water.position);
    bool horizontal = normal.y > 0.65;
    if (horizontal) path = max(path * 0.24, max(0.0, thickness) / max(0.24, -flatRay.y));

    float distortion = waterRefractionEdge(screenUV) * smoothstep(0.18, 0.55, thickness)
                     * (1.0 - smoothstep(9.0, 16.0, path))
                     * waterDetailCoverage(length(water.position), -direction.y, water.nearTerrain);
    distortion = saturate(distortion * (float(WATER_REFRACTION_STRENGTH) * 0.01));
    if (horizontal && distortion > 0.001) {
        vec3 ripple = refract(direction, normal, 1.0 / 1.333) - flatRay;
        vec3 point = bottom.position + ripple * min(5.0, path * 0.54) * distortion;
        vec4 clip = gbufferProjection * gbufferModelView * vec4(point, 1.0);
        vec2 pixel = 1.0 / vec2(textureSize(colortex0, 0));
        vec2 offset = clamp(clip.xy / max(0.01, clip.w) * 0.5 + 0.5 - screenUV, -3.0 * pixel, 3.0 * pixel);
        vec2 at = screenUV + offset;
        Surface shifted = readOpaque(at);
        Surface wet = readInterface(at, shifted);
        if (shifted.valid && wet.fluidInterface && wet.material == MAT_WATER && shifted.material == bottom.material) {
            vec3 face = receiverNormal(bottom);
            float samePlane = 1.0 - smoothstep(0.035, 0.13, abs(dot(face, shifted.position - bottom.position)));
            float sameSide = smoothstep(0.92, 0.995, dot(face, receiverNormal(shifted)));
            float sameWater = 1.0 - smoothstep(0.04, 0.16, abs(wet.position.y - water.position.y));
            // Refraction displaces the texture within a face. Its lighting remains anchored to the face.
            bottom.albedo = mix(bottom.albedo, shifted.albedo, distortion * samePlane * sameSide * sameWater);
        }
    }
    vec3 radiance = shadeOpaque(bottom, vec4(0.0), localLight, 1.0, water.position.y);
    if (glassInRange()) {
        vec3 ray = bottom.position - water.position;
        radiance *= glassPath(water.position, normalOrUp(ray), min(96.0, length(ray)), true).rgb;
    }
    return mix(scattering, radiance, waterSurfaceTransmission(max(0.09, path)));
}

vec3 throughGlass(Surface glass, Surface opaque, vec3 direction, vec3 radiance) {
    vec3 tint = glassFilter(glass.material, glass.albedo, true);
    if (glass.nearTerrain && glassInRange()) {
        float limit = opaque.valid ? clamp(dot(opaque.position - glass.position, direction), 0.0, 96.0) : 96.0;
        tint = glassPath(glass.position, direction, limit, true, glass.material, toDisplay(glass.albedo)).rgb;
    }
    return radiance * tint;
}

vec3 aboveWaterRadiance(Surface surface, Surface opaque, vec3 direction, vec3 opaqueColor,
                        vec4 reflection, vec4 localLight, vec4 layer,
                        float distanceToSurface, float airAccess) {
    vec3 result = opaque.valid ? opaqueColor : skySample(direction);
    if (surface.fluidInterface) {
        vec3 normal = reflectionNormal(surface);
        float incidence = dot(normal, normalize(-surface.position));
        bool water = surface.material == MAT_WATER;
        vec3 fresnel = interfaceFresnel(surface, incidence);
        vec3 transmitted = water ? waterDiffuse(surface, opaque, direction, localLight)
                                 : throughGlass(surface, opaque, direction, result);
        result = transmitted * (1.0 - fresnel) + interfaceRadiance(surface, reflection);
        result = mix(result, aerialPerspective(result, direction, distanceToSurface), airAccess);
    } else {
        if (opaque.valid) result = mix(result, aerialPerspective(result, direction, distanceToSurface), airAccess);
        result = result * (1.0 - layer.a) + layer.rgb;
    }
    // Reject clouds gathered from neighbouring pixels if this ray ends before
    // it reaches the cloud layer.
    float cameraY = cameraPosition.y;
    float endY = cameraY + direction.y * distanceToSurface;
    bool canReachClouds = max(cameraY, endY) > CLOUD_BASE && min(cameraY, endY) < CLOUD_TOP;
    if (canReachClouds) {
        vec4 cloud = texture(colortex10, screenUV);
        result = result * cloud.a + cloud.rgb;
    }
    return result;
}

vec3 belowWaterRadiance(Surface boundary, Surface opaque, vec3 direction, vec3 opaqueColor,
                        vec4 reflection, float distanceToBoundary, float eyeDepth, float exitWeight) {
    float solidDistance = opaque.valid ? length(opaque.position) : 148.0;
    if (exitWeight <= 0.0) return waterPathRadiance(opaqueColor, solidDistance, eyeDepth);

    vec3 result = opaqueColor;
    vec3 normal = cameraFacingNormal(boundary);
    float fresnel = waterFresnel(dot(-direction, normal), 1.333);
    vec3 internal = mix(underwaterAmbient(eyeDepth) * 1.12, reflection.rgb, reflection.a);
    if (fresnel < 1.0) {
        vec3 escaped = refract(direction, normal, 1.333);
        vec3 disk = max(vec3(0.0), skyBase(escaped, true) - skyBase(escaped, false));
        vec3 outside = (environmentLookup(escaped) + disk) * sunlightAccess(boundary.light.y);
        if (opaque.valid && opaque.position.y > boundary.position.y + 0.09) outside = opaqueColor;
        result = mix(outside, internal, fresnel);
    } else {
        result = internal;
    }
    vec3 throughSurface = waterPathRadiance(result, distanceToBoundary, eyeDepth);
    if (exitWeight >= 1.0) return throughSurface;
    vec3 throughWater = waterPathRadiance(opaqueColor, solidDistance, eyeDepth);
    return mix(throughWater, throughSurface, exitWeight);
}

void main() {
    Surface opaque = readOpaque(screenUV);
    Surface surface = readInterface(screenUV, opaque);
    vec3 direction = viewDirection(geometryUV(geometryPixel(screenUV)));
    vec4 reflection = filteredReflection(surface);
    vec4 localLight = sampleLocalLight(screenUV, opaque);

    float airDistance = surface.valid ? length(surface.position) : 1900.0;
    float immersed = immersionWeight();
    float airAccess = atmosphericSunAccess(surface, opaque);
    float waterLevel = immersed > 0.003 ? waterDepthAtEye() : UNKNOWN_WATER_LEVEL;
    bool throughWater = surface.fluidInterface && surface.material == MAT_WATER;
    ivec2 pixel = geometryPixel(screenUV);
    int layerMaterial = interfaceMaterial(texelFetch(colortex4, pixel, 0).w);
    vec4 layer = isGlass(layerMaterial) ? vec4(0.0) : texelFetch(colortex3, pixel, 0);
    vec3 result = vec3(0.0);
    if (immersed < 0.997) {
        vec3 opaqueColor = opaque.valid && !throughWater
            ? shadeOpaque(opaque, surface.fluidInterface ? vec4(0.0) : reflection, localLight, 0.0, 0.0) : vec3(0.0);
        bool underwaterMirror = throughWater && surface.position.y > 0.0;
        result = aboveWaterRadiance(surface, opaque, direction, opaqueColor,
                                    underwaterMirror ? vec4(0.0) : reflection, localLight,
                                    layer, airDistance, airAccess);
    }
    float waterDistance = 0.0;
    float waterAccess = 0.0;
    if (immersed > 0.003) {
        vec3 opaqueColor = opaque.valid
            ? shadeOpaque(opaque, surface.fluidInterface ? vec4(0.0) : reflection, localLight, 1.0, waterLevel) : vec3(0.0);
        if (surface.fluidInterface && isGlass(surface.material))
            opaqueColor = throughGlass(surface, opaque, direction, opaqueColor);
        float exitWeight;
        Surface boundary = underwaterBoundary(surface, opaque, direction, exitWeight);
        waterDistance = underwaterRayDistance(boundary, opaque, exitWeight);
        waterAccess = underwaterSunAccess(boundary, exitWeight);
        bool useReflection = throughWater && surface.position.y > 0.0;
        vec3 waterColor = belowWaterRadiance(boundary, opaque, direction, opaqueColor,
                                             useReflection ? reflection : vec4(0.0), length(boundary.position), waterLevel, exitWeight);
        result = mix(result, waterColor, immersed);
    }
    float volumeAccess = mix(airAccess, waterAccess, immersed);
    vec3 scattering = volumeAccess > 0.0
        ? scatteringSample(direction, airScatteringDistance(surface, opaque), waterDistance, immersed, waterLevel) * volumeAccess
        : vec3(0.0);
    result += scattering;

    vec4 precipitation = texture(colortex12, screenUV) * (1.0 - immersed);
    result = result * (1.0 - precipitation.a) + precipitation.rgb;

#if DEBUG_VIEW == 1
    result = opaque.valid ? opaque.albedo : vec3(0.0);
#elif DEBUG_VIEW == 2
    result = opaque.valid ? diffuseBounce(opaque, receiverNormal(opaque)) : vec3(0.0);
#elif DEBUG_VIEW == 3
    result = reflection.rgb;
#elif DEBUG_VIEW == 4
    vec3 geometric = receiverNormal(opaque);
    float depth = waterLevel == UNKNOWN_WATER_LEVEL ? 0.0 : max(0.0, waterLevel - opaque.position.y);
    result = opaque.valid ? opaqueSunVisibility(opaque, geometric, sunDirection(), depth) : vec3(0.0);
#elif DEBUG_VIEW == 5
    float measured = waterColumnLevel(vec3(0.0));
    result = isEyeInWater != 1 ? vec3(0.0) : measured == UNKNOWN_WATER_LEVEL
        ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.5 + 0.5 * fract(cameraPosition.y + measured), 0.0);
#elif DEBUG_VIEW == 6
    result = scattering * 6.0;
#endif
    outScene = vec4(max(result, vec3(0.0)), 1.0);
}
