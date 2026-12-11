#ifndef IVORY_WATER
#define IVORY_WATER
#include "/lib/options.glsl"

struct WaveField {
    vec2 slope;
    vec3 curvature;
};

vec3 waterCellHash(vec2 cell) {
    vec3 p = fract(vec3(cell.x, cell.y, cell.x + cell.y) * vec3(0.1031, 0.11369, 0.13787));
    p += dot(p, p.yzx + 19.19);
    return fract((p.xxy + p.yzz) * p.zyx);
}

// Each cell contains an independently phased, compact packet of travelling
// waves. The envelope and its first derivative are zero at its support edge.
// The support plus the maximum centre offset is smaller than a cell.
WaveField wavePackets(vec2 p, float time, float scale, float magnitude, float angularSpeed, bool focus) {
    p *= scale;
    vec2 cell = floor(p);
    WaveField result = WaveField(vec2(0.0), vec3(0.0));
    for (int y = 0; y < 2; ++y) {
        for (int x = 0; x < 2; ++x) {
            vec2 id = cell + vec2(x, y);
            vec3 seed = waterCellHash(id + vec2(76.0, 34.0) * angularSpeed);
            vec2 delta = p - id - (seed.xy - 0.5) * 0.26;
            const float inverseRadiusSquared = 1.52;
            float support = 1.0 - inverseRadiusSquared * dot(delta, delta);
            if (support <= 0.0) continue;
            float angle = 0.74 + (seed.z - 0.50) * 2.82;
            vec2 direction = vec2(cos(angle), sin(angle));
            vec2 vector = direction * mix(4.5, 9.1, seed.y);
            float phase = dot(delta, vector) - time * angularSpeed * mix(0.78, 1.22, seed.x)
                        + 6.2831853 * seed.z;
            float wave = sin(phase);
            float derivative = cos(phase);
            float square = support * support;
            float window = square * support;
            vec2 gradient = -2.0 * inverseRadiusSquared * delta;
            float amplitude = magnitude * mix(0.58, 1.28, seed.x);
            result.slope += amplitude * scale * (window * derivative * vector + 3.0 * square * gradient * wave);
            if (focus) {
                vec3 waveOuter = vec3(vector.x * vector.x, vector.x * vector.y, vector.y * vector.y);
                vec3 crossTerm = vec3(2.0 * gradient.x * vector.x, dot(gradient, vector.yx),
                                      2.0 * gradient.y * vector.y);
                vec3 envelopeOuter = vec3(gradient.x * gradient.x, gradient.x * gradient.y, gradient.y * gradient.y);
                vec3 envelopeHessian = 6.0 * support * envelopeOuter
                    - 6.0 * inverseRadiusSquared * square * vec3(1.0, 0.0, 1.0);
                result.curvature += (amplitude * scale * scale)
                    * (envelopeHessian * wave + 3.0 * square * derivative * crossTerm - window * wave * waveOuter);
            }
        }
    }
    return result;
}

vec3 waterNormal(vec3 position, vec3 normal, vec3 camera, float time, float wind) {
    float top = abs(normal.y);
    if (WATER_WAVE_STRENGTH == 0 || top < 0.3) return normal;
    vec2 world = position.xz + camera.xz;
    float distanceToWater = max(0.01, length(position));
    float incidence = abs(position.y) / distanceToWater;
    float footprint = distanceToWater / max(0.18, incidence);
    float swell = 1.0 - smoothstep(110.0, 410.0, footprint);
    float ripples = 1.0 - smoothstep(26.0, 116.0, footprint);
    float capillary = 1.0 - smoothstep(5.0, 35.0, footprint);
    vec2 slope = vec2(0.0);
    if (swell > 0.0)
        slope += swell * wavePackets(world, time, 0.126, 0.085, 1.26, false).slope;
    if (ripples > 0.0)
        slope += ripples * wavePackets(world, time, 0.49, 0.023, 2.33, false).slope;
    if (capillary > 0.0)
        slope += capillary * wavePackets(world, time, 1.72, 0.0052, 4.2, false).slope;
    return normalize(normal + vec3(-slope.x, 0.0, -slope.y) * top * (1.0 + 0.40 * wind)
                    * (float(WATER_WAVE_STRENGTH) * 0.01));
}

vec3 waterTransmission(float pathLength) {
    return exp(-min(pathLength, 90.0) * vec3(0.233, 0.098, 0.069) * (float(WATER_ABSORPTION) * 0.01));
}

vec3 waterSurfaceTransmission(float pathLength) {
    float opacity = 0.072 * smoothstep(0.06, 4.0, pathLength) * (float(WATER_ABSORPTION) * 0.01);
    return waterTransmission(pathLength) * (1.0 - opacity);
}

float advanceImmersion(float previous, float target, float seconds) {
    return mix(target, clamp(previous, 0.0, 1.0), exp(-10.5 * clamp(seconds, 0.0, 0.10)));
}

float waterExitDistance(float heightAboveEye, float elevation, float opaqueDistance) {
    if (heightAboveEye <= 0.0 || elevation <= 0.0008) return -1.0;
    float at = heightAboveEye / elevation;
    return at < opaqueDistance ? at : -1.0;
}

float waterRefractionEdge(vec2 uv) {
    vec2 edge = min(uv, 1.0 - uv);
    return smoothstep(0.006, 0.105, min(edge.x, edge.y));
}

float waterDetailCoverage(float distanceToWater, float viewElevation, bool nearTerrain) {
    float grazing = 1.0 - smoothstep(0.06, 0.27, viewElevation);
    float start = mix(115.0, 60.0, grazing);
    float end = mix(255.0, 152.0, grazing);
    if (!nearTerrain) {
        start *= 0.84;
        end *= 0.84;
    }
    return 1.0 - smoothstep(start, end, distanceToWater);
}

float waterFocus(vec2 world, float time, float lightDistance, bool onSurface) {
    // Use the curvature of the visible waves. Broader swells bend the bands,
    // while short ripples disappear as the refracted light travels farther.
    vec3 curvature = wavePackets(world, time, 0.49, 0.023, 2.33, true).curvature;
    if (onSurface) {
        curvature += 0.8 * wavePackets(world, time, 0.126, 0.085, 1.26, true).curvature;
        float fine = 0.26 * (1.0 - smoothstep(2.0, 7.0, lightDistance));
        if (fine > 0.0)
            curvature += fine * wavePackets(world, time, 1.72, 0.0052, 4.2, true).curvature;
    }
    float travel = onSurface ? min(lightDistance * 0.53, 4.4) : min(lightDistance * 0.29, 3.6);
    vec3 area = vec3(1.0, 0.0, 1.0) - curvature * travel * (float(WATER_WAVE_STRENGTH) * 0.01);
    float jacobian = area.x * area.z - area.y * area.y;
    // A finite sun disc rounds off the peaks where the projected rays cross.
    float blur = onSurface ? mix(0.37, 0.74, smoothstep(6.0, 21.0, lightDistance)) : 0.72;
    return sqrt((1.0 + blur * blur) / (jacobian * jacobian + blur * blur));
}

float waterFresnel(float incidence, float ratio) {
    float cosI = clamp(incidence, 0.0, 1.0);
    float sinT2 = ratio * ratio * (1.0 - cosI * cosI);
    if (sinT2 >= 1.0) return 1.0;
    float cosT = sqrt(max(0.0, 1.0 - sinT2));
    float s = (ratio * cosI - cosT) / max(0.0001, ratio * cosI + cosT);
    float p = (cosI - ratio * cosT) / max(0.0001, cosI + ratio * cosT);
    return 0.5 * (s * s + p * p);
}

#endif
