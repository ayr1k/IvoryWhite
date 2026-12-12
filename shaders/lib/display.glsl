
#include "/lib/scene.glsl"

/*
const int colortex0Format = RGBA8;
const int colortex1Format = RGBA16F;
const int colortex2Format = RGBA8;
const int colortex3Format = RGBA16F;
const int colortex4Format = RGBA32F;
const int colortex5Format = RGBA16F;
const int colortex6Format = R32F;
const int colortex7Format = RGBA16F;
const int colortex8Format = RGBA32F;
const int colortex9Format = RGBA32F;
const int colortex10Format = RGBA16F;
const int colortex11Format = RGBA16F;
const int colortex12Format = RGBA16F;
const int colortex13Format = RGBA16F;
const int colortex14Format = RGBA16F;
const int colortex15Format = RGBA16F;
const int shadowcolor0Format = RGBA8;
*/

const vec4 colortex0ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex1ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex2ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex3ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex4ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex6ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex12ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const bool colortex7Clear = false;
const bool colortex8Clear = false;
const bool colortex9Clear = false;
const bool colortex13Clear = false;
const bool colortex14Clear = false;
const bool colortex5MipmapEnabled = true;
const int shadowMapResolution = SHADOW_RESOLUTION;
const float shadowDistance = 104.0;
const float shadowIntervalSize = 0.0;
const float voxelDistance = 67.0;
const bool shadowtex0Nearest = true;
const bool shadowcolor0Nearest = false;
const vec4 shadowcolor0ClearColor = vec4(0.0, 0.0, 1.0, 1.0);
const bool shadowHardwareFiltering = false;

uniform sampler2D colortex5;

in vec2 screenUV;
layout(location = 0) out vec4 displayColor;

float filmCurve(float x) {
    return x * (2.02 * x + 0.018) / (x * (2.10 * x + 0.635) + 0.123);
}

// Tone controls operate on the peak before RGB reconstruction. Each term
// vanishes at both ends so a closed cave stays black and white stays white.
float toneShape(float p, vec3 adjustments) {
    float inverse = 1.0 - p;
    return p + p * inverse * (adjustments.x * (p - 0.32)
         + adjustments.y * inverse * inverse * inverse - adjustments.z * p * p);
}

vec3 filmGrade(vec3 hdr, float day) {
    // Contrast, shadow detail and shoulder. Style zero uses the 0.2.0 curve.
#if COLOR_STYLE == 1
    const vec3 curve = vec3(0.12, 0.16, 0.21);
    const vec3 shade = vec3(0.034, -0.006, -0.048);
    const vec3 light = vec3(-0.012, 0.002, 0.026);
    const float saturation = -0.025;
#elif COLOR_STYLE == 2
    const vec3 curve = vec3(0.39, 0.07, 0.39);
    const vec3 shade = vec3(-0.115, 0.031, 0.086);
    const vec3 light = vec3(0.097, 0.008, -0.115);
    const float saturation = -0.075;
#elif COLOR_STYLE == 3
    const vec3 curve = vec3(-0.19, 0.26, 0.31);
    const vec3 shade = vec3(0.154, 0.002, -0.101);
    const vec3 light = vec3(0.095, -0.002, -0.154);
    const float saturation = -0.105;
#elif COLOR_STYLE == 4
    const vec3 curve = vec3(0.16, 0.23, 0.11);
    const vec3 shade = vec3(-0.046, 0.014, 0.106);
    const vec3 light = vec3(-0.116, 0.006, 0.173);
    const float saturation = -0.055;
#else
    const vec3 curve = vec3(0.0);
    const vec3 shade = vec3(0.0);
    const vec3 light = vec3(0.0);
    const float saturation = 0.0;
#endif
    const float strength = float(STYLE_STRENGTH) * 0.01;
    const vec3 manual = vec3(float(COLOR_CONTRAST - 100) * 0.014,
                             float(SHADOW_DETAIL - 100) * 0.012,
                             float(HIGHLIGHT_ROLLOFF - 100) * 0.012);
    float peak = max(hdr.r, max(hdr.g, hdr.b));
    float shaped = toneShape(filmCurve(peak), manual + curve * strength);
    vec3 mapped = hdr * (shaped / max(peak, 0.00001));
    float brightness = luminance(mapped);
    float rolloff = 0.19 * smoothstep(0.68, 0.95, brightness);
    mapped = mix(mapped, vec3(brightness), rolloff);

    float chroma = max(mapped.r, max(mapped.g, mapped.b)) - min(mapped.r, min(mapped.g, mapped.b));
    float tint = 1.0 - 0.72 * smoothstep(0.09, 0.62, chroma);
    float shadows = 1.0 - smoothstep(0.05, 0.33, brightness);
    float highlights = smoothstep(0.37, 0.92, brightness) * mix(0.52, 1.0, day);
    vec3 balance = vec3(-0.066, 0.008, 0.104) * shadows + vec3(0.034, -0.003, -0.062) * highlights;
    balance += strength * (shade * shadows + light * highlights);
    balance += vec3(0.17, 0.017, -0.19) * (float(COLOR_TEMPERATURE) * 0.01);
    vec3 color = toDisplay(clamp(mapped * (1.0 + tint * balance), 0.0, 1.0));
    float vibrance = 0.078 * day * (1.0 - smoothstep(0.095, 0.55, chroma));
    float sat = (1.0 + vibrance + saturation * strength) * (float(COLOR_SATURATION) * 0.01);
    return mix(vec3(luminance(color)), color, sat);
}

float edgeLuma(vec3 color) {
    float level = luminance(color);
    return sqrt(max(0.0, level) / (0.32 + max(0.0, level)));
}

bool glassAt(vec2 uv) {
    vec4 face = texelFetch(colortex4, geometryPixel(uv), 0);
    return face.z > 0.0 && isGlass(interfaceMaterial(face.w));
}

float depthAt(vec2 uv) {
    ivec2 pixel = geometryPixel(uv);
    return opaqueLinearDepth(pixel, geometryUV(pixel), texelFetch(colortex2, pixel, 0).z);
}

float distantStripeCoverage(vec2 uv, vec2 stepY, float north, float south, float center, float east, float west) {
    float change = min(abs(center - north), abs(center - south));
    if (change <= 0.025 || (center - north) * (center - south) <= 0.0) return 0.0;
    ivec2 pixel = geometryPixel(uv);
    float depth = voxyOpaqueDepth(pixel, texelFetch(colortex2, pixel, 0).z);
    if (depth < 145.0) return 0.0;
    ivec2 upper = geometryPixel(uv + stepY);
    ivec2 lower = geometryPixel(uv - stepY);
    float depthAbove = voxyOpaqueDepth(upper, texelFetch(colortex2, upper, 0).z);
    float depthBelow = voxyOpaqueDepth(lower, texelFetch(colortex2, lower, 0).z);
    float depthChange = max(abs(depthAbove - depth), abs(depthBelow - depth)) / depth;
    float continuity = 1.0 - smoothstep(0.022, 0.11, depthChange);
    float horizontal = abs(east - center) + abs(west - center);
    float agreement = 1.0 - smoothstep(0.1, 0.72, (abs(north - south) + 0.45 * horizontal) / change);
    return 0.71 * continuity * agreement * smoothstep(145.0, 480.0, depth) * smoothstep(0.025, 0.115, change);
}

vec3 sampleDisplayScene() {
    vec3 center = textureLod(colortex5, screenUV, 0.0).rgb;
#if DEBUG_VIEW == 0
    vec2 texel = 1.0 / vec2(textureSize(colortex5, 0));
    vec3 northColor = textureLod(colortex5, screenUV + vec2(0.0, texel.y), 0.0).rgb;
    vec3 southColor = textureLod(colortex5, screenUV - vec2(0.0, texel.y), 0.0).rgb;
    vec3 eastColor = textureLod(colortex5, screenUV + vec2(texel.x, 0.0), 0.0).rgb;
    vec3 westColor = textureLod(colortex5, screenUV - vec2(texel.x, 0.0), 0.0).rgb;
    float north = edgeLuma(northColor);
    float south = edgeLuma(southColor);
    float east = edgeLuma(eastColor);
    float west = edgeLuma(westColor);
    float middle = edgeLuma(center);
    float low = min(middle, min(min(north, south), min(east, west)));
    float high = max(middle, max(max(north, south), max(east, west)));
    float span = high - low;
    float threshold = max(0.026, high * 0.077);
    float stripe = distantStripeCoverage(screenUV, vec2(0.0, texel.y), north, south, middle, east, west);
    vec3 stripeColor = 0.5 * (northColor + southColor);
    if (span > threshold) {
        bool glass = glassAt(screenUV);
        // A filter spanning this boundary would mix tinted and untinted background.
        if (glassAt(screenUV + vec2(texel.x, 0.0)) != glass || glassAt(screenUV - vec2(texel.x, 0.0)) != glass
            || glassAt(screenUV + vec2(0.0, texel.y)) != glass || glassAt(screenUV - vec2(0.0, texel.y)) != glass)
            return center;
#if AA_STRENGTH > 0
        float ne = edgeLuma(textureLod(colortex5, screenUV + texel, 0.0).rgb);
        float nw = edgeLuma(textureLod(colortex5, screenUV + texel * vec2(-1, 1), 0.0).rgb);
        float se = edgeLuma(textureLod(colortex5, screenUV + texel * vec2(1, -1), 0.0).rgb);
        float sw = edgeLuma(textureLod(colortex5, screenUV - texel, 0.0).rgb);
        vec2 gradient = vec2(2.0 * (east - west) + ne + se - nw - sw,
                             2.0 * (north - south) + ne + nw - se - sw);
        float magnitude = length(gradient);
        vec2 axis = abs(gradient.x) > abs(gradient.y) ? vec2(texel.x, 0) : vec2(0, texel.y);
        float distanceToSurface = depthAt(screenUV);
        float separation = max(abs(depthAt(screenUV + axis) - distanceToSurface),
                               abs(depthAt(screenUV - axis) - distanceToSurface));
        float silhouette = smoothstep(0.28, 1.15, separation / (0.10 + 0.022 * distanceToSurface));
        float strength = smoothstep(threshold, threshold + 0.078, span) * (float(AA_STRENGTH) * 0.01);
        if (magnitude > 0.001) {
            vec2 normal = gradient / magnitude;
            float diagonal = smoothstep(0.08, 0.58, min(abs(normal.x), abs(normal.y)));
            float coherence = smoothstep(0.55, 2.7, magnitude / span);
            vec2 offset = normal * texel * 0.56;
            vec3 across = 0.5 * (textureLod(colortex5, screenUV + offset, 0.0).rgb
                              + textureLod(colortex5, screenUV - offset, 0.0).rgb);
            vec3 antialiased = mix(center, across, strength * max(0.54 * silhouette, 0.47 * diagonal * coherence));
            return mix(antialiased, stripeColor, stripe);
        }
        if (silhouette > 0.0) {
            vec3 adjacent = 0.25 * (northColor + southColor + eastColor + westColor);
            return mix(mix(center, adjacent, 0.24 * strength * silhouette), stripeColor, stripe);
        }
#endif
    }
    return mix(center, stripeColor, stripe);
#endif
    return center;
}

void main() {
    vec3 hdr = sampleDisplayScene();
#if DEBUG_VIEW == 0
    vec3 glow = max(textureLod(colortex5, screenUV, 3.0).rgb - vec3(0.94), vec3(0.0)) * 0.72
              + max(textureLod(colortex5, screenUV, 5.0).rgb - vec3(1.08), vec3(0.0)) * 0.28;
    float adaptation = clamp(texelFetch(colortex9, ivec2(0), 0).r, 0.62, 1.69);
    hdr = (hdr + min(glow, vec3(3.0)) * BLOOM_STRENGTH) * (exp2(EXPOSURE_BIAS) * adaptation);
    vec3 color = filmGrade(hdr, daylight());
#else
    vec3 color = toDisplay(clamp(hdr, 0.0, 1.0));
#endif
    displayColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
