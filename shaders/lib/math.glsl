#ifndef IVORY_MATH
#define IVORY_MATH

const float PI = 3.14159265359;

float saturate(float value) {
    return clamp(value, 0.0, 1.0);
}

float luminance(vec3 value) {
    return dot(value, vec3(0.2126, 0.7152, 0.0722));
}

vec3 toLinear(vec3 value) {
    return mix(pow(max((value + 0.055) / 1.055, vec3(0.0)), vec3(2.4)),
               value / 12.92, lessThanEqual(value, vec3(0.04045)));
}

vec3 toDisplay(vec3 value) {
    return mix(1.055 * pow(max(value, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055,
               value * 12.92, lessThanEqual(value, vec3(0.0031308)));
}

vec3 viewPosition(vec2 uv, float depth, mat4 invProjection) {
    vec4 point = invProjection * vec4(vec3(uv, depth) * 2.0 - 1.0, 1.0);
    return point.xyz / point.w;
}

vec3 normalOrUp(vec3 normal) {
    return dot(normal, normal) > 0.001 ? normalize(normal) : vec3(0, 1, 0);
}

vec2 encodeNormal(vec3 n) {
    n /= max(0.00001, abs(n.x) + abs(n.y) + abs(n.z));
    vec2 signs = mix(vec2(-1.0), vec2(1.0), greaterThanEqual(n.xy, vec2(0.0)));
    return n.z >= 0.0 ? n.xy : (1.0 - abs(n.yx)) * signs;
}

vec3 decodeNormal(vec2 oct) {
    vec3 n = vec3(oct, 1.0 - abs(oct.x) - abs(oct.y));
    vec2 signs = mix(vec2(-1.0), vec2(1.0), greaterThanEqual(n.xy, vec2(0.0)));
    n.xy -= signs * max(-n.z, 0.0);
    return normalize(n);
}

uint randomBits(inout uint state) {
    state = state * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

float randomFloat(inout uint state) {
    return float(randomBits(state) >> 8u) * (1.0 / 16777216.0);
}

vec2 randomPair(inout uint state) {
    float x = randomFloat(state);
    return vec2(x, randomFloat(state));
}

mat3 tangentFrame(vec3 normal) {
    vec3 axis = abs(normal.y) < 0.95 ? vec3(0, 1, 0) : vec3(1, 0, 0);
    vec3 tangent = normalize(cross(axis, normal));
    return mat3(tangent, cross(normal, tangent), normal);
}

vec3 cosineDirection(vec3 normal, vec2 random) {
    float radius = sqrt(random.x);
    float angle = 2.0 * PI * random.y;
    return tangentFrame(normal) * vec3(radius * cos(angle), radius * sin(angle),
                                         sqrt(1.0 - random.x));
}

#endif
