#ifndef IVORY_GLASS
#define IVORY_GLASS
#include "/lib/voxel_shapes.glsl"

uniform usampler2D ivorySolarGlassSampler;

bool glassInRange() {
    return texelFetch(ivorySolarGlassSampler, GLASS_PRESENCE_TEXEL, 0).r != 0u;
}

vec3 voxelGlassFilter(int material, uint voxel, bool viewRay) {
    return glassFilter(material, toLinear(voxelColor(voxel)), viewRay);
}

vec4 glassPath(vec3 origin, vec3 direction, float limit, bool viewRay, int frontMaterial, vec3 frontColor) {
    vec3 start = origin + voxelOffset(cameraPosition);
    vec3 reciprocal = inverseRay(direction);
    vec3 stepPositive = vec3(greaterThanEqual(direction, vec3(0.0)));
    bool hasFront = isGlass(frontMaterial);
    vec3 transmission = hasFront ? glassFilter(frontMaterial, toLinear(frontColor), true) : vec3(1.0);
    float count = hasFront ? 1.0 : 0.0;
    float previousExit = hasFront ? 0.024 : -1.0;
    int previousMaterial = frontMaterial;
    vec3 previousColor = frontColor;
    float at = 0.0;
    for (int step = 0; step < 178 && at < limit; ++step) {
        ivec3 cell = ivec3(floor(start + direction * (at + 0.0003)));
        if (!insideVoxel(cell)) break;
        ivec3 brick = cell / VOXEL_BRICK_SIZE;
        bool glassBrick = (texelFetch(ivoryCoarseSampler, brick, 0).r & BRICK_GLASS) != 0u;
        vec3 edge = glassBrick ? vec3(cell) + stepPositive : (vec3(brick) + stepPositive) * float(VOXEL_BRICK_SIZE);
        vec3 crossing = (edge - start) * reciprocal;
        float next = max(at + 0.0002, min(crossing.x, min(crossing.y, crossing.z)));
        if (glassBrick) {
            uint voxel = texelFetch(ivoryVoxelSampler, cell, 0).r;
            int material = voxelMaterial(voxel);
            if (isGlass(material)) {
                float end = min(next, limit);
                if (viewRay) {
                    vec2 interval = glassCellSpan(cell, start, reciprocal, at, end);
                    if (interval.x < interval.y) {
                        vec3 color = voxelColor(voxel);
                        bool sameDye = material != MAT_STAINED_GLASS
                            || all(lessThanEqual(abs(color - previousColor), vec3(2.5 / 31.0)));
                        // Adjacent glass with the same dye shares one visible interface.
                        bool connected = interval.x <= previousExit + 0.0015 && material == previousMaterial && sameDye;
                        bool recordedFront = hasFront && count == 1.0 && interval.x <= 0.012;
                        if (!connected && !recordedFront) {
                            transmission *= glassFilter(material, toLinear(color), true);
                            count += 1.0;
                        }
                        previousExit = interval.y;
                        previousMaterial = material;
                        previousColor = color;
                    }
                } else if (crossesGlassShape(cell, start, direction, reciprocal, at, end)) {
                    vec3 edgeCells = min(vec3(cell), vec3(VOXEL_SIZE - 1 - cell));
                    float coverage = smoothstep(0.0, 4.0, min(edgeCells.x, min(edgeCells.y, edgeCells.z)));
                    transmission *= mix(vec3(1.0), voxelGlassFilter(material, voxel, false), coverage);
                    count += 1.0;
                }
                if (max(transmission.r, max(transmission.g, transmission.b)) < 0.004) break;
            }
        }
        at = next;
    }
    return vec4(transmission, count);
}

vec4 glassPath(vec3 origin, vec3 direction, float limit, bool viewRay) {
    return glassPath(origin, direction, limit, viewRay, MAT_DEFAULT, vec3(0.0));
}

bool projectedGlass(vec3 position) {
    vec2 uv = shadowCoordinates(position).xy;
    if (any(lessThan(uv, vec2(0.0))) || any(greaterThanEqual(uv, vec2(1.0)))) return false;
    ivec2 pixel = ivec2(uv * float(GLASS_PROJECTION_SIZE));
    return texelFetch(ivorySolarGlassSampler, pixel, 0).r != 0u;
}

vec3 solarGlassTransmission(vec3 position, vec3 light, bool filterEdges) {
    if (!glassInRange() || !projectedGlass(position)) return vec3(1.0);
    vec3 middle = glassPath(position + light * 0.041, light, 100.0, false).rgb;
    if (!filterEdges) return middle;
    mat3 frame = tangentFrame(light);
    vec3 offset = 0.115 * frame[0] + 0.057 * frame[1];
    return middle * 0.50 + 0.25 * (glassPath(position + offset, light, 100.0, false).rgb
                                 + glassPath(position - offset, light, 100.0, false).rgb);
}

#endif
