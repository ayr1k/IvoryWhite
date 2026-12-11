
#ifndef IVORY_TRACE
#define IVORY_TRACE
#include "/lib/voxel_shapes.glsl"

struct Hit {
    uint payload;
    vec3 position;
    vec3 normal;
    float opacity;
};

const int TRACE_ALL = 0;
const int TRACE_SOLID = 1;
const int TRACE_POROUS = 2;
const int TRACE_LOCAL_LIGHT = 3;

float maskTexel(uint mask, ivec2 pixel) {
    ivec2 at = clamp(pixel, ivec2(0), ivec2(3));
    return float((mask >> uint(at.x + 4 * at.y)) & 1u);
}

float cardOpacity(uint mask, vec2 uv) {
    if ((mask & VOXEL_CARD_MASK) == 0u)
        return 0.46 * (1.0 - smoothstep(0.11, 0.27, abs(uv.x - 0.5)));
    vec2 at = 4.0 * uv - 0.5;
    ivec2 origin = ivec2(floor(at));
    vec2 f = fract(at);
    float lower = mix(maskTexel(mask, origin), maskTexel(mask, origin + ivec2(1, 0)), f.x);
    float upper = mix(maskTexel(mask, origin + ivec2(0, 1)), maskTexel(mask, origin + ivec2(1, 1)), f.x);
    return 0.82 * smoothstep(0.19, 0.88, mix(lower, upper, f.y));
}

float intersectPlant(uint mask, vec3 start, vec3 direction, float entry, float limit,
                     out float first, out vec3 normal) {
    float transmission = 1.0;
    first = limit;
    normal = -direction;
    for (int plane = 0; plane < 2; ++plane) {
        vec2 axis = vec2(0.70710678, plane == 0 ? 0.70710678 : -0.70710678);
        vec2 across = vec2(-axis.y, axis.x);
        float incidence = dot(across, direction.xz);
        if (abs(incidence) < 0.0001) continue;
        float distanceAlong = dot(across, vec2(0.5) - start.xz) / incidence;
        if (distanceAlong < entry - 0.0005 || distanceAlong >= limit) continue;
        vec3 point = start + direction * distanceAlong;
        vec2 uv = vec2(0.5 + dot(axis, point.xz - 0.5) / 0.90, 1.0 - point.y);
        if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) continue;
        float opacity = cardOpacity(mask, uv);
        transmission *= 1.0 - opacity;
        if (opacity > 0.005 && distanceAlong < first) {
            first = distanceAlong;
            normal = vec3(across.x, 0.0, across.y) * -sign(incidence);
        }
    }
    return 1.0 - transmission;
}

Hit traceVoxelRay(vec3 origin, vec3 direction, float limit, int mode, ivec3 sourceCell, out vec3 glass) {
    vec3 offset = voxelOffset(cameraPosition);
    vec3 start = origin + offset;
    vec3 invDirection = inverseRay(direction);
    ivec3 stepDirection = ivec3(mix(vec3(-1.0), vec3(1.0), greaterThanEqual(direction, vec3(0.0))));
    vec3 stepPositive = vec3(greaterThanEqual(direction, vec3(0.0)));
    float distanceAlong = 0.0;
    float transmission = 1.0;
    glass = vec3(1.0);
    vec3 normal = -direction;

    for (int step = 0; step < 118 && distanceAlong < limit; ++step) {
        vec3 point = start + direction * (distanceAlong + 0.0003);
        ivec3 cell = ivec3(floor(point));
        if (!insideVoxel(cell) || all(equal(cell, sourceCell))) break;

        ivec3 brick = cell / VOXEL_BRICK_SIZE;
        bool emptyBrick = texelFetch(ivoryCoarseSampler, brick, 0).r == 0u;
        vec3 edge = vec3(cell) + stepPositive;
        if (emptyBrick) edge = (vec3(brick) + stepPositive) * float(VOXEL_BRICK_SIZE);
        vec3 crossing = (edge - start) * invDirection;
        int axis = crossing.x < crossing.y
            ? (crossing.x < crossing.z ? 0 : 2)
            : (crossing.y < crossing.z ? 1 : 2);
        float next = max(crossing[axis], distanceAlong + 0.0002);
        if (!emptyBrick) {
            uint voxel = texelFetch(ivoryVoxelSampler, cell, 0).r;
            int material = voxelMaterial(voxel);
            if (voxel != 0u) {
                if (isGlass(material)) {
                    if (mode == TRACE_LOCAL_LIGHT && crossesGlassShape(cell, start, direction, invDirection, distanceAlong, min(limit, next)))
                        glass *= voxelGlassFilter(material, voxel, false);
                } else if (isCrossPlant(material)) {
                    if (mode != TRACE_SOLID) {
                        uint mask = texelFetch(ivoryShapeSampler, cell, 0).r;
                        float first;
                        vec3 face;
                        float opacity = intersectPlant(mask, start - vec3(cell), direction, distanceAlong, limit, first, face);
                        if (mode == TRACE_LOCAL_LIGHT) {
                            transmission *= 1.0 - opacity;
                            if (transmission < 0.015) return Hit(voxel, origin + direction * first, face, 1.0 - transmission);
                        } else if (opacity > 0.32) {
                            return Hit(voxel, origin + direction * first, face, opacity);
                        }
                    }
                } else if (!isVegetation(material)) {
                    int shape = int(texelFetch(ivoryShapeSampler, cell, 0).r);
                    if (shape == 0) return Hit(voxel, point - offset, normal, 1.0);
                    vec3 face;
                    float hit = hitVoxelShape(shape, start - vec3(cell), direction, invDirection, distanceAlong, limit, face);
                    if (hit < limit) return Hit(voxel, origin + direction * hit, face, 1.0);
                } else if (mode == TRACE_POROUS || mode == TRACE_ALL || mode == TRACE_LOCAL_LIGHT) {
                    // Resolve a porous leaf volume through the cell. The shape
                    // stays fixed in world space when the voxel grid moves.
                    vec3 center = vec3(cell) + 0.5;
                    vec3 worldCell = vec3(cell - VOXEL_ORIGIN) + voxelAnchor(cameraPosition);
                    vec3 variation = fract(worldCell.yzx * 0.1031 + worldCell.zxy * 0.13787);
                    center += (variation - 0.5) * 0.19;
                    float radius = mix(0.27, 0.40, variation.z);
                    vec3 bias = point - center;
                    float projected = dot(bias, direction);
                    float discriminant = projected * projected - dot(bias, bias) + radius * radius;
                    if (discriminant > 0.0 && projected < 0.0) {
                        float travel = max(0.0, -projected - sqrt(discriminant));
                        if (distanceAlong + travel < limit) {
                            vec3 leaf = point + direction * travel;
                            if (mode == TRACE_LOCAL_LIGHT) {
                                transmission *= 1.0 - 0.59 * smoothstep(0.0, radius, sqrt(discriminant));
                            } else {
                                return Hit(voxel, leaf - offset, normalOrUp(leaf - center), 1.0);
                            }
                        }
                    }
                }
            }
        }

        distanceAlong = next;
        normal = vec3(0.0);
        normal[axis] = -float(stepDirection[axis]);
    }
    return Hit(0u, origin + direction * limit, vec3(0.0), 1.0 - transmission);
}

Hit traceVoxelRay(vec3 origin, vec3 direction, float limit, int mode, ivec3 sourceCell) {
    vec3 unused;
    return traceVoxelRay(origin, direction, limit, mode, sourceCell, unused);
}

Hit traceVoxel(vec3 origin, vec3 direction, float limit, int mode) {
    return traceVoxelRay(origin, direction, limit, mode, ivec3(-1));
}

Hit traceVoxel(vec3 origin, vec3 direction, float limit, bool ignoreFoliage) {
    return traceVoxel(origin, direction, limit, ignoreFoliage ? TRACE_SOLID : TRACE_ALL);
}

Hit traceVoxel(vec3 origin, vec3 direction, float limit) {
    return traceVoxel(origin, direction, limit, TRACE_ALL);
}

vec3 hitRadiance(Hit hit) {
    int material = voxelMaterial(hit.payload);
    vec3 albedo = terrainAlbedo(material, toLinear(voxelColor(hit.payload)));
    float skyLight = voxelLight(hit.payload).y;
    float blockLight = voxelLight(hit.payload).x;
    float emission = voxelEmission(hit.payload);
    float visibility = shadowVisibility(hit.position + hit.normal * 0.06, hit.normal);
    vec3 light = sunDirection();
    vec3 direct = sunIrradiance() * (saturate(dot(hit.normal, light)) * visibility * sunlightAccess(skyLight) / PI);
    if (visibility > 0.003 && solarShadowWeight() > 0.0)
        direct *= solarGlassTransmission(hit.position + hit.normal * 0.064, light, false);
    return albedo * (direct + ambientLight(hit.normal, vec2(blockLight, skyLight)) * 0.8)
         + surfaceGlow(material, albedo, emission);
}

#endif
