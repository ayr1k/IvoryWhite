
#ifndef IVORY_ATMOSPHERE
#define IVORY_ATMOSPHERE

uniform sampler2D colortex15;

vec3 environmentLookup(vec3 direction) {
    vec2 uv = vec2(atan(direction.z, direction.x) / (2.0 * PI),
                   asin(clamp(direction.y, -1.0, 1.0)) / PI) + 0.5;
    return textureLod(colortex15, uv, 0.0).rgb;
}

float atmosphericHash(vec3 point) {
    point = fract(point * vec3(0.1031, 0.11369, 0.13787));
    point += dot(point, point.yxz + 19.19);
    return fract((point.x + point.y) * point.z);
}

float atmosphericNoise(vec3 point) {
    vec3 cell = floor(point);
    vec3 f = fract(point);
    f = f * f * (3.0 - 2.0 * f);
    float low = mix(mix(atmosphericHash(cell), atmosphericHash(cell + vec3(1, 0, 0)), f.x),
                    mix(atmosphericHash(cell + vec3(0, 1, 0)), atmosphericHash(cell + vec3(1, 1, 0)), f.x), f.y);
    float high = mix(mix(atmosphericHash(cell + vec3(0, 0, 1)), atmosphericHash(cell + vec3(1, 0, 1)), f.x),
                     mix(atmosphericHash(cell + vec3(0, 1, 1)), atmosphericHash(cell + vec3(1, 1, 1)), f.x), f.y);
    return mix(low, high, f.z);
}

#include "/lib/night_sky.glsl"

const float CLOUD_BASE = 187.0;
const float CLOUD_TOP = 288.0;

// The weather field covers whole banks. The volume breaks up their tops and
// sides using a different scale than the weather signal.
float cloudDensity(vec3 position, float rain, bool detail) {
    float height = (position.y - CLOUD_BASE) / (CLOUD_TOP - CLOUD_BASE);
    if (height <= 0.0 || height >= 1.0) return 0.0;
    vec2 wind = vec2(0.74, -0.32) * frameTimeCounter;
    vec2 world = position.xz + wind;
    vec2 p = mat2(0.80, -0.60, 0.60, 0.80) * world / vec2(202.0, 166.0);
    float bend = atmosphericNoise(vec3(p * 0.38, 9.9));
    vec2 warped = p + vec2(bend - 0.5, 0.5 - bend) * 1.29 + height * vec2(0.18, -0.07);
    float bank = atmosphericNoise(vec3(warped * 0.83, 11.5));
    float threshold = mix(0.563, 0.33, rain) + 0.28 * (1.0 - float(CLOUD_COVERAGE) * 0.01);
    if (bank < threshold - 0.18) return 0.0;
    vec3 shape = vec3(warped.x, height * 1.7, warped.y);
    float lumps = atmosphericNoise(shape * 1.74 + vec3(3.1, 0.62, 5.2));
    float body = bank + (lumps - 0.45) * 0.46 - threshold;
    float vertical = smoothstep(0.02, 0.22, height)
                   * (1.0 - smoothstep(0.35 + smoothstep(0.46, 0.86, bank) * 0.39, 0.98, height));
    vertical *= float(CLOUD_DENSITY) * 0.01;
    if (!detail || body < -0.09) return smoothstep(-0.02, 0.22, body) * vertical;
    float erosion = atmosphericNoise(shape * 4.82 + vec3(2.7, 1.8, 0.3));
    float edge = body + (erosion - 0.53) * 0.23;
    if (edge > -0.063 && edge < 0.20) {
        float fine = atmosphericNoise(shape * 10.7 + vec3(1.7, 4.1, 2.8));
        edge += (fine - 0.53) * 0.094;
    }
    return smoothstep(-0.015, 0.25, edge) * vertical;
}

vec3 skyBase(vec3 direction, bool solarDisk) {
    vec3 color = environmentRadiance(direction);
    vec3 sun = sunDirection();
    float cosine = clamp(dot(direction, sun), -1.0, 1.0);
    float visible = smoothstep(-0.035, 0.035, direction.y);
    float offset = max(0.0, 1.0 - cosine);
    float outerHalo = exp(-offset * 68.0) * 0.13;
    float innerHalo = exp(-offset * 400.0) * 0.47;
    float collar = exp(-offset * 2500.0) * 0.34;
    vec3 haloColor = mix(sunIrradiance(), vec3(luminance(sunIrradiance())), 0.29);
    color += haloColor * (outerHalo + innerHalo + collar) * visible;
    if (solarDisk) {
        float disk = smoothstep(cos(radians(SUN_RADIUS + 0.10)),
                                cos(radians(SUN_RADIUS - 0.07)), cosine);
        color += sunIrradiance() * (disk * 16.0 * visible);
    }
    return color + nightSky(direction, solarDisk);
}

struct CloudPath {
    vec3 light;
    float transmission;
};

CloudPath integrateCloud(vec3 origin, vec3 direction, float maximum, int samples, bool detail) {
    CloudPath clear = CloudPath(vec3(0.0), 1.0);
#ifdef VOLUMETRIC_CLOUDS
    float first = 0.0;
    float last = min(maximum, 1900.0);
    if (abs(direction.y) < 0.0002) {
        if (origin.y <= CLOUD_BASE || origin.y >= CLOUD_TOP) return clear;
        last = min(last, 610.0);
    } else {
        vec2 slab = (vec2(CLOUD_BASE, CLOUD_TOP) - origin.y) / direction.y;
        first = max(0.0, min(slab.x, slab.y));
        last = min(last, max(slab.x, slab.y));
    }
    if (last <= first) return clear;

    vec3 sunlight = sunDirection();
    vec3 sunColor = sunIrradiance();
    float day = daylight();
    vec3 moon = moonDirection();
    float moonAbove = smoothstep(-0.02, 0.12, moon.y) * moonIllumination();
    float lookingAtMoon = pow(saturate(dot(direction, moon)), 12.0);
    vec3 skyFill = mix(vec3(0.012, 0.021, 0.042), vec3(0.19, 0.23, 0.32), day);
    float forward = pow(saturate(dot(direction, sunlight)), 8.0);
    int stepCount = detail ? clamp(int(ceil((last - first) / 25.0)), samples, 2 * samples) : samples;
    float stride = (last - first) / float(stepCount);
    float moonStrength = moonAbove * (1.0 - day) * (1.0 - rainStrength);
    float transmittance = 1.0;
    vec3 radiance = vec3(0.0);
    for (int index = 0; index < stepCount && transmittance > 0.015; ++index) {
        float distanceAlong = first + (float(index) + 0.5) * stride;
        vec3 point = origin + direction * distanceAlong;
        float density = cloudDensity(point, rainStrength, detail);
        if (density < 0.001) continue;
        float opacity = 1.0 - exp(-density * stride * 0.068);
        float sunDepth = sunColor.r > 0.0 ? cloudDensity(point + sunlight * 32.0, rainStrength, false) : 0.0;
        float moonDepth = moonStrength > 0.0 ? cloudDensity(point + moon * 32.0, rainStrength, false) : 0.0;
        float visibility = exp(-3.7 * (sunDepth + density * 0.20));
        float moonVisibility = exp(-3.7 * (moonDepth + density * 0.20));
        float altitude = saturate((point.y - CLOUD_BASE) / (CLOUD_TOP - CLOUD_BASE));
        vec3 moonScatter = vec3(0.072, 0.111, 0.177) * (0.24 + 0.76 * lookingAtMoon)
                         * moonStrength * moonVisibility;
        vec3 light = skyFill * (0.36 + 0.80 * altitude) + moonScatter
                   + sunColor * (0.046 + 0.35 * visibility + 0.21 * forward * visibility);
        radiance += light * transmittance * opacity;
        transmittance *= 1.0 - opacity;
    }
    float fade = exp(-first * (0.00036 + 0.00036 * rainStrength));
    return CloudPath(radiance * fade, mix(1.0, transmittance, fade));
#else
    return clear;
#endif
}

vec3 cloudSky(vec3 origin, vec3 direction, int samples, bool solarDisk) {
    CloudPath cloud = integrateCloud(origin, direction, 1900.0, samples, solarDisk);
    return skyBase(direction, solarDisk) * cloud.transmission + cloud.light;
}

const float FOG_SCALE_HEIGHT = 33.0;

float hazeAt(float altitude) {
    return exp(-max(0.0, altitude - 60.0) / FOG_SCALE_HEIGHT);
}

float hazeExtinction() {
    return 0.00075 + rainStrength * 0.0023;
}

// Integrate the exponential density along the ray, splitting at the sea-level clamp.
float hazeIntegral(float height, float vertical, float distanceToSurface) {
    float endHeight = height + vertical * distanceToSurface;
    if (abs(vertical) < 0.001) return distanceToSurface * hazeAt(height);
    if (height <= 60.0 && endHeight <= 60.0) return distanceToSurface;
    float below = 0.0;
    if (height <= 60.0 && endHeight > 60.0) {
        below = (60.0 - height) / vertical;
        height = 60.0;
    } else if (endHeight <= 60.0) {
        below = (endHeight - 60.0) / vertical;
        endHeight = 60.0;
    }
    return max(0.0, below + FOG_SCALE_HEIGHT * (hazeAt(height) - hazeAt(endHeight)) / vertical);
}

float hazeTransmission(vec3 direction, float distanceToSurface) {
    float integral = hazeIntegral(cameraPosition.y, direction.y, distanceToSurface);
    return exp((-integral * hazeExtinction() - 0.000065 * distanceToSurface) * (float(FOG_DENSITY) * 0.01));
}

vec3 hazeColor(vec3 direction) {
    vec3 sky = environmentRadiance(vec3(direction.x, max(0.03, direction.y), direction.z));
    return sky * mix(vec3(0.67, 0.78, 0.94), vec3(0.55, 0.65, 0.77), daylight());
}

float volumetricSunPhase(float cosine, float anisotropy) {
    float term = 1.0 + anisotropy * anisotropy - 2.0 * anisotropy * cosine;
    return (1.0 - anisotropy * anisotropy) / (4.0 * PI * term * sqrt(term));
}

float volumeIntervalEnd(int index, float extent) {
    float t = float(index + 1) / float(SHAFT_SAMPLES * 2);
    return extent * t * t;
}

const float AIR_SHAFT_RANGE = 112.0;

float airShaftNode(int index) {
    float t = float(index + 1) / float(SHAFT_SAMPLES * 3);
    return AIR_SHAFT_RANGE * (0.065 * t + 0.935 * t * t);
}

float airShaftDensity(float altitude, float twilight) {
    float height = max(0.0, altitude - 62.0);
    float density = 0.76 * exp(-height / 43.0) + 0.24 * exp(-height / 150.0);
    return density * (1.0 + 0.32 * twilight + 0.24 * rainStrength);
}

vec3 airShaftVisibility(vec3 direction, vec3 light, vec3 shadowStart, vec3 shadowDirection, float distanceAlong) {
    float radius = 1.95 + min(5.4, 0.080 * distanceAlong);
    float visibility = volumeShadowSample(shadowStart + shadowDirection * distanceAlong, distanceAlong, radius, 0.0);
    if (visibility <= 0.002) return vec3(visibility);
    return visibility * solarGlassTransmission(direction * distanceAlong, light, false);
}

vec3 scatteredSun(vec3 direction, float distanceToSurface) {
#ifdef VOLUMETRIC_LIGHT
    vec3 light = sunDirection();
    float shadowWeight = solarShadowWeight();
    if (AIR_SHAFT_STRENGTH == 0 || SUN_INTENSITY == 0 || shadowWeight <= 0.0 || distanceToSurface <= 0.0)
        return vec3(0.0);

    float cosine = clamp(dot(direction, light), -1.0, 1.0);
    float phase = 0.94 * volumetricSunPhase(cosine, 0.65) + 0.46 * volumetricSunPhase(cosine, 0.29);
    vec3 shadowStart = shadowCoordinates(vec3(0.0));
    vec3 shadowDirection = shadowCoordinates(direction) - shadowStart;
    float twilight = (1.0 - smoothstep(0.04, 0.63, light.y)) * daylight();
    float extinction = 0.0048 + rainStrength * 0.0039;
    float transmission = 1.0;
    vec3 scattered = vec3(0.0);
    float first = 0.0;
    vec3 nearVisibility = airShaftVisibility(direction, light, shadowStart, shadowDirection, first);
    float extent = min(distanceToSurface, AIR_SHAFT_RANGE);
    for (int index = 0; index < SHAFT_SAMPLES * 3; ++index) {
        float node = airShaftNode(index);
        float last = min(extent, node);
        float stride = last - first;
        vec3 farVisibility = airShaftVisibility(direction, light, shadowStart, shadowDirection, node);
        // Clip the final interval without sliding the visibility samples.
        vec3 visibility = mix(nearVisibility, farVisibility, 0.5 * stride / (node - first));
        float height = cameraPosition.y + direction.y * (first + 0.5 * stride);
        float airMass = airShaftDensity(height, twilight) * stride;
        float opticalDepth = airMass * extinction;
        float segmentTransmission = exp(-opticalDepth);
        float integratedMass = opticalDepth < 0.002 ? airMass * (1.0 - 0.5 * opticalDepth)
                                                   : (1.0 - segmentTransmission) / extinction;
        scattered += transmission * integratedMass * visibility;
        transmission *= segmentTransmission;
        if (last >= extent) break;
        first = last;
        nearVisibility = farVisibility;
    }
    return sunIrradiance() * (scattered * shadowWeight * extinction * 1.045 * phase)
         * (1.0 - smoothstep(185.0, 326.0, cameraPosition.y)) * (float(AIR_SHAFT_STRENGTH) * 0.01);
#else
    return vec3(0.0);
#endif
}

vec3 aerialPerspective(vec3 radiance, vec3 direction, float distanceToSurface) {
    float transmission = hazeTransmission(direction, distanceToSurface);
    return mix(hazeColor(direction), radiance, transmission);
}

#endif
