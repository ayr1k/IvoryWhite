
#ifndef IVORY_NIGHT_SKY
#define IVORY_NIGHT_SKY

uniform vec3 moonPosition;
uniform int moonPhase;

float moonIllumination() {
    return 0.5 + 0.5 * cos(float(moonPhase) * (PI / 4.0));
}

vec3 moonDirection() {
    return normalOrUp(mat3(gbufferModelViewInverse) * moonPosition);
}

vec3 stars(vec3 direction) {
    vec2 grid = vec2(atan(direction.z, direction.x) / (2.0 * PI) + 0.5,
                     asin(clamp(direction.y, -1.0, 1.0)) / PI + 0.5) * vec2(343.0, 172.0);
    vec2 cell = floor(grid);
    float seed = atmosphericHash(vec3(cell, 4.0));
    if (seed < 0.971 || direction.y < 0.0) return vec3(0.0);
    vec2 point = vec2(atmosphericHash(vec3(cell, 7.0)), atmosphericHash(vec3(cell, 9.0)));
    float radius = mix(0.062, 0.17, smoothstep(0.974, 0.999, seed));
    float intensity = 1.0 - smoothstep(radius * 0.26, radius, length(fract(grid) - (0.24 + 0.52 * point)));
    vec3 tint = mix(vec3(0.76, 0.85, 1.00), vec3(1.00, 0.85, 0.79), point.y);
    return tint * intensity * (0.41 + smoothstep(0.994, 1.0, seed) * 0.65)
         * smoothstep(0.01, 0.18, direction.y);
}

vec3 moonSky(vec3 direction, bool showDisc) {
    vec3 moon = moonDirection();
    float cosine = dot(moon, direction);
    float visibility = smoothstep(-0.025, 0.045, moon.y);
    float phase = float(moonPhase) * (PI / 4.0);
    float lit = moonIllumination();
    float angularOffset = max(0.0, 1.0 - cosine);
    float halo = exp(-angularOffset * 135.0) * 0.045 + exp(-angularOffset * 850.0) * 0.07;
    vec3 color = vec3(0.38, 0.55, 0.90) * (halo * lit);
    const float moonRadius = 0.039;
    if (!showDisc || cosine < sqrt(1.0 - moonRadius * moonRadius)) return color * visibility;

    mat3 moonBasis = tangentFrame(moon);
    vec2 xy = vec2(dot(direction, moonBasis[0]), dot(direction, moonBasis[1])) / moonRadius;
    float radius = length(xy);
    if (radius >= 1.0) return color * visibility;
    vec3 surface = vec3(xy, sqrt(max(0.0, 1.0 - radius * radius)));
    vec3 sunSide = normalize(vec3(sin(phase), 0.065, cos(phase)));
    float terminator = smoothstep(-0.065, 0.065, dot(surface, sunSide));
    float mare = atmosphericNoise(surface * 3.1 + vec3(1, 2, 0));
    float detail = atmosphericNoise(surface * 9.0 + vec3(3, 0, 2));
    float textureValue = 0.47 + 0.45 * smoothstep(0.22, 0.77, mare) + 0.08 * detail;
    float limb = 1.0 - smoothstep(0.94, 1.0, radius);
    color += vec3(0.77, 0.83, 0.91) * (0.013 + 1.27 * terminator) * textureValue * limb;
    return color * visibility;
}

vec3 auroraRadiance(vec3 direction) {
#ifdef AURORA
    float height = direction.y;
    if (AURORA_STRENGTH == 0 || height < 0.025) return vec3(0.0);
    float azimuth = atan(direction.z, direction.x);
    vec2 bearing = vec2(cos(azimuth), sin(azimuth));
    float clock = frameTimeCounter * 0.027;
    vec3 radiance = vec3(0.0);
    for (int index = 0; index < 3; ++index) {
        float ribbon = float(index);
        float bend = sin(azimuth * 2.0 + ribbon * 2.1 + clock)
                   + 0.39 * sin(azimuth * 4.0 - ribbon * 1.3 - clock * 0.53);
        float base = 0.19 + ribbon * 0.16 + bend * (0.075 + 0.033 * ribbon);
        float weave = atmosphericNoise(vec3(bearing * (6.1 + ribbon), 1.4 + clock + ribbon * 7.0));
        float altitude = height - base + (weave - 0.5) * 0.084;
        float band = exp(-abs(altitude) * 25.0);
        float plume = smoothstep(-0.03, 0.027, altitude) * exp(-max(0.0, altitude) * 7.9);
        vec2 slant = vec2(-bearing.y, bearing.x) * (altitude * 2.5);
        float strands = atmosphericNoise(vec3(bearing * 39.0 + slant, ribbon * 4.8 + clock * 1.15));
        float span = smoothstep(-0.31, 0.55, sin(azimuth + 1.6 * ribbon + 0.86));
        float density = span * smoothstep(0.22, 0.73, weave);
        vec3 green = mix(vec3(0.018, 0.158, 0.111), vec3(0.043, 0.136, 0.170), ribbon * 0.40);
        vec3 purple = vec3(0.097, 0.042, 0.153) * smoothstep(0.006, 0.18, altitude);
        radiance += (green * band + (green * 0.35 + purple) * plume * (0.35 + 0.65 * strands)) * density;
    }
    return radiance * smoothstep(0.025, 0.13, height) * (1.0 - smoothstep(0.89, 1.0, height))
         * (float(AURORA_STRENGTH) * 0.01);
#else
    return vec3(0.0);
#endif
}

vec3 nightSky(vec3 direction, bool showDisc) {
    float night = 1.0 - smoothstep(-0.30, -0.11, sunDirection().y);
    if (night <= 0.001) return vec3(0.0);
    float drySky = pow(1.0 - rainStrength, 2.0);
    float starsVisibility = 1.0 - moonIllumination() * 0.24;
    return night * drySky * (stars(direction) * starsVisibility * (float(STAR_BRIGHTNESS) * 0.01)
           + moonSky(direction, showDisc) + auroraRadiance(direction));
}
#endif
