#ifndef IVORY_LOCAL_LIGHTS
#define IVORY_LOCAL_LIGHTS
#include "/lib/emitter_data.glsl"

float localLightAttenuation(float level, float distanceToLight, float reach) {
    float fade = 1.0 - smoothstep(reach * 0.55, reach, distanceToLight);
    return 4.6 * level * fade / (1.0 + 0.52 * distanceToLight * distanceToLight);
}

vec3 localLightVisibility(vec3 origin, vec3 lightPosition, float radius, float trim, int samples, ivec3 sourceCell) {
    mat3 frame = tangentFrame(normalOrUp(lightPosition - origin));
    vec3 visible = vec3(0.0);
    for (int index = 0; index < samples; ++index) {
        float angle = float(index) * 2.39996323;
        float disk = radius * sqrt(float(index) / max(1.0, float(samples - 1)));
        vec3 target = lightPosition + disk * (cos(angle) * frame[0] + sin(angle) * frame[1]);
        vec3 ray = target - origin;
        float distanceToLight = length(ray);
        vec3 direction = ray / max(0.001, distanceToLight);
        vec3 glass;
        Hit blocker = traceVoxelRay(origin, direction, max(0.0, distanceToLight - trim), TRACE_LOCAL_LIGHT, sourceCell, glass);
        visible += glass * (1.0 - blocker.opacity);
    }
    return visible / float(samples);
}

uniform usampler3D ivoryEmitterBricksSampler;
uniform usampler3D ivoryEmitterSampler;

vec4 placedIrradiance(Surface surface) {
    vec3 gridOffset = voxelOffset(cameraPosition);
    vec3 grid = surface.position + gridOffset;
    vec3 origin = surface.position + receiverNormal(surface) * 0.065;
    const float reach = 10.0;
    float blockSize = float(VOXEL_BRICK_SIZE);
    ivec3 first = max(ivec3(0), ivec3(floor((grid - reach) / blockSize)));
    ivec3 last = min(textureSize(ivoryEmitterBricksSampler, 0) - 1, ivec3(floor((grid + reach) / blockSize)));
    vec3 sum = vec3(0.0);
    float represented = 0.0;
    for (int z = first.z; z <= last.z; ++z) {
        for (int y = first.y; y <= last.y; ++y) {
            for (int x = first.x; x <= last.x; ++x) {
                ivec3 brick = ivec3(x, y, z);
                vec3 brickStart = vec3(brick) * blockSize;
                vec3 separation = max(max(brickStart - grid, grid - brickStart - blockSize), vec3(0.0));
                if (dot(separation, separation) >= reach * reach) continue;
                uvec4 lights = texelFetch(ivoryEmitterBricksSampler, brick, 0);
                if (all(equal(lights, uvec4(0u)))) continue;
                for (int slice = 0; slice < VOXEL_BRICK_SIZE; ++slice) {
                    uint emitters = lights[slice];
                    bool dense = bitCount(emitters) > 4;
                    vec3 combined = vec3(0.0);
                    float brightest = 0.0;
                    vec3 representative = vec3(0.0);
                    ivec3 representativeCell = ivec3(-1);
                    while (emitters != 0u) {
                        int index = findLSB(emitters);
                        emitters &= emitters - 1u;
                        ivec3 cell = brick * VOXEL_BRICK_SIZE + ivec3(index & 3, index >> 2, slice);
                        uint light = texelFetch(ivoryEmitterSampler, cell, 0).r;
                        vec3 position = vec3(cell) + vec3(0.5, emitterHeight(light), 0.5) - gridOffset;
                        vec3 offset = position - surface.position;
                        float distanceToLight = length(offset);
                        float level = emitterLevel(light);
                        float lightReach = min(reach, 3.0 + 10.0 * level);
                        float estimated = max(0.0, level - distanceToLight / 15.0);
                        represented = max(represented, estimated * (1.0 - smoothstep(lightReach - 1.5, lightReach, distanceToLight)));
                        float incidence = saturate(dot(surface.normal, offset / max(0.05, distanceToLight)));
                        float energy = incidence * localLightAttenuation(level, distanceToLight, lightReach);
                        if (energy < 0.002) continue;
                        vec3 incoming = emitterColor(light) * energy;
                        if (dense) {
                            combined += incoming;
                            if (energy > brightest) {
                                brightest = energy;
                                representative = position;
                                representativeCell = cell;
                            }
                        } else {
                            sum += incoming * localLightVisibility(origin, position, 0.24, 0.04, 3, cell);
                        }
                    }
                    // A dense row contributes every emitter's color with one shared visibility estimate.
                    if (dense && brightest > 0.0)
                        sum += combined * localLightVisibility(origin, representative, 0.28, 0.04, 3, representativeCell);
                }
            }
        }
    }
    float coverage = localLightingCoverage(length(surface.position)) * smoothstep(0.052, 0.16, surface.light.x);
    float analytic = smoothstep(0.45, 0.91, represented / max(0.065, surface.light.x));
    float peak = max(sum.r, max(sum.g, sum.b));
    vec3 light = sum * (coverage * min(1.0, 4.0 / max(0.01, peak))) * (float(BLOCK_LIGHT_INTENSITY) * 0.01);
    return vec4(light, analytic * coverage);
}
#endif
