#ifndef IVORY_VOXEL_SHAPES
#define IVORY_VOXEL_SHAPES
#include "/lib/voxel_data.glsl"

uniform usampler3D ivoryVoxelSampler;
uniform usampler3D ivoryCoarseSampler;
uniform usampler3D ivoryShapeSampler;
uniform usampler2D ivoryShapeTable;

vec3 inverseRay(vec3 direction) {
    return mix(vec3(1.0), vec3(-1.0), lessThan(direction, vec3(0.0)))
         / max(abs(direction), vec3(0.000001));
}

vec3 unpackShapePoint(uint point) {
    return vec3(point & 511u, (point >> 9u) & 511u, (point >> 18u) & 511u) / 256.0;
}

float hitVoxelShape(int shape, vec3 startInCell, vec3 direction, vec3 inverseDirection,
                    float entry, float limit, out vec3 normal) {
    int boxes = int(texelFetch(ivoryShapeTable, ivec2(0, shape), 0).r);
    float nearest = limit;
    normal = -direction;
    for (int index = 1; index <= boxes; ++index) {
        uvec2 bounds = texelFetch(ivoryShapeTable, ivec2(index, shape), 0).rg;
        vec3 a = (unpackShapePoint(bounds.r) - startInCell) * inverseDirection;
        vec3 b = (unpackShapePoint(bounds.g) - startInCell) * inverseDirection;
        vec3 front = min(a, b);
        vec3 back = max(a, b);
        float first = max(entry, max(front.x, max(front.y, front.z)));
        float last = min(back.x, min(back.y, back.z));
        if (first > last || first >= nearest) continue;
        nearest = first;
        int axis = front.x >= max(front.y, front.z) ? 0 : (front.y >= front.z ? 1 : 2);
        normal = vec3(0.0);
        normal[axis] = -sign(direction[axis]);
    }
    return nearest;
}

bool crossesGlassShape(ivec3 cell, vec3 start, vec3 direction, vec3 reciprocal, float first, float last) {
    int shape = int(texelFetch(ivoryShapeSampler, cell, 0).r);
    if (shape == 0) return true;
    vec3 face;
    return hitVoxelShape(shape, start - vec3(cell), direction, reciprocal, first, last, face) < last;
}

vec2 glassCellSpan(ivec3 cell, vec3 start, vec3 reciprocal, float first, float last) {
    int shape = int(texelFetch(ivoryShapeSampler, cell, 0).r);
    if (shape == 0) return vec2(first, last);
    vec3 local = start - vec3(cell);
    vec2 interval = vec2(last, first);
    int boxes = int(texelFetch(ivoryShapeTable, ivec2(0, shape), 0).r);
    for (int index = 1; index <= boxes; ++index) {
        uvec2 bounds = texelFetch(ivoryShapeTable, ivec2(index, shape), 0).rg;
        vec3 a = (unpackShapePoint(bounds.r) - local) * reciprocal;
        vec3 b = (unpackShapePoint(bounds.g) - local) * reciprocal;
        vec3 front = min(a, b), back = max(a, b);
        float entry = max(first, max(front.x, max(front.y, front.z)));
        float exit = min(last, min(back.x, min(back.y, back.z)));
        if (entry < exit) interval = vec2(min(interval.x, entry), max(interval.y, exit));
    }
    return interval;
}

#endif
