#ifndef IVORY_MATERIALS
#define IVORY_MATERIALS
#include "/lib/options.glsl"
#include "/lib/math.glsl"
#include "/lib/shape_materials.glsl"

const int MAT_DEFAULT = 0;
const int MAT_STONE = 1;
const int MAT_WOOD = 2;
const int MAT_METAL = 3;
const int MAT_GLASS = 4;
const int MAT_WATER = 5;
const int MAT_WARM_LIGHT = 6;
const int MAT_COOL_LIGHT = 7;
const int MAT_LEAVES = 8;
const int MAT_SOIL = 9;
const int MAT_POLISHED = 10;
const int MAT_RED_LIGHT = 11;
const int MAT_FADED_METAL = 12;
const int MAT_THIN = 13;
const int MAT_MAGMA = 14;
const int MAT_PLANT = 15;
const int MAT_LAVA = 16;
const int MAT_CRYING_OBSIDIAN = 17;
const int MAT_LANTERN = 18;
const int MAT_SOUL_LANTERN = 19;
const int MAT_CHERRY_LEAVES = 20;
const int MAT_FIRE = 21;
const int MAT_SOUL_FIRE = 22;
const int MAT_GLOWSTONE = 23;
const int MAT_CROSS_PLANT = 24;
const int MAT_WATER_PLANT = 25;
const int MAT_TINTED_GLASS = 26;
const int MAT_STAINED_GLASS = 27;
const int BLOCK_TALL_PLANT_LOWER = 10026;
const int BLOCK_TALL_PLANT_UPPER = 10027;
const int BLOCK_SUNFLOWER_HEAD = 10028;
const int BLOCK_STATIC_CROSS_PLANT = 10029;
const int BLOCK_TINTED_GLASS = 10030;
const int BLOCK_STAINED_GLASS = 10031;
const float SHADOW_PLANT_CLASS = 0.88;
const float ENTITY_DEPTH_TAG = 0.0625;

bool isCanopy(int material) {
    return material == MAT_LEAVES || material == MAT_CHERRY_LEAVES;
}

bool isCrossPlant(int material) {
    return material == MAT_CROSS_PLANT || material == MAT_WATER_PLANT;
}

bool isWindPlant(int material) {
    return material == MAT_PLANT || material == MAT_CROSS_PLANT;
}

bool isVegetation(int material) {
    return isCanopy(material) || isWindPlant(material) || material == MAT_WATER_PLANT;
}

bool isFlame(int material) {
    return material == MAT_FIRE || material == MAT_SOUL_FIRE;
}

bool isGlass(int material) {
    return material == MAT_GLASS || material == MAT_STAINED_GLASS || material == MAT_TINTED_GLASS;
}

int materialId(int blockId) {
    if (blockId == BLOCK_TALL_PLANT_LOWER || blockId == BLOCK_TALL_PLANT_UPPER
        || blockId == BLOCK_STATIC_CROSS_PLANT) return MAT_CROSS_PLANT;
    if (blockId == BLOCK_SUNFLOWER_HEAD) return MAT_PLANT;
    if (blockId == BLOCK_TINTED_GLASS) return MAT_TINTED_GLASS;
    if (blockId == BLOCK_STAINED_GLASS) return MAT_STAINED_GLASS;
    if (blockId >= FIRST_SHAPED_BLOCK && blockId < AFTER_SHAPED_BLOCK) return shapedMaterial(blockId);
    if (blockId >= FIRST_NO_VOXEL_BLOCK && blockId < AFTER_NO_VOXEL_BLOCK) return blockId - FIRST_NO_VOXEL_BLOCK;
    return blockId >= 10001 && blockId <= 10025 ? blockId - 10000 : MAT_DEFAULT;
}

// The third half-float packs two signed offsets as one exact integer.
// Wider motion uses larger steps to keep the full sway within that range.
const float PLANT_OFFSET_SCALE = 12800.0 / float(max(100, PLANT_WIND_STRENGTH));

float encodePlantOffset(vec2 offset) {
    ivec2 steps = clamp(ivec2(round(offset * PLANT_OFFSET_SCALE)), ivec2(-32), ivec2(31));
    return float(steps.x + steps.y * 64 + 32);
}

vec2 decodePlantOffset(float code) {
    int bits = int(code) + 2048;
    return vec2(ivec2(bits & 63, bits >> 6) - 32) / PLANT_OFFSET_SCALE;
}

float roughnessFor(int material) {
    switch (material) {
        case MAT_STONE: return 0.86;
        case MAT_WOOD: return 0.74;
        case MAT_METAL: return 0.27;
        case MAT_FADED_METAL: return 0.43;
        case MAT_GLASS: return 0.09;
        case MAT_STAINED_GLASS: return 0.09;
        case MAT_TINTED_GLASS: return 0.09;
        case MAT_WATER: return 0.082;
        case MAT_POLISHED: return 0.39;
        case MAT_CRYING_OBSIDIAN: return 0.36;
        case MAT_LEAVES: return 0.58;
        case MAT_CHERRY_LEAVES: return 0.76;
        case MAT_PLANT: return 0.71;
        case MAT_CROSS_PLANT: return 0.72;
        case MAT_WATER_PLANT: return 0.74;
        case MAT_SOIL: return 0.94;
        default: return 0.76;
    }
}

vec3 fresnelBase(int material, vec3 albedo) {
    if (material == MAT_METAL) return clamp(albedo, vec3(0.12), vec3(0.90));
    if (material == MAT_FADED_METAL) return mix(vec3(0.035), albedo, 0.56);
    if (material == MAT_WATER) return vec3(0.020);
    if (isGlass(material)) return vec3(0.042);
    if (isCanopy(material)) return vec3(material == MAT_CHERRY_LEAVES ? 0.025 : 0.049);
    return vec3(0.035);
}

vec3 fresnelSchlick(vec3 base, float cosine) {
    return base + (1.0 - base) * pow(1.0 - saturate(cosine), 5.0);
}

vec3 emitterTint(int material, vec3 albedo) {
    if (material == MAT_COOL_LIGHT) return vec3(0.43, 0.76, 1.0);
    if (material == MAT_RED_LIGHT) return vec3(1.0, 0.11, 0.04);
    if (material == MAT_WARM_LIGHT) return vec3(1.0, 0.54, 0.23);
    if (material == MAT_GLOWSTONE) return vec3(1.0, 0.66, 0.22);
    if (material == MAT_FIRE) return vec3(1.0, 0.49, 0.19);
    if (material == MAT_SOUL_FIRE) return vec3(0.19, 0.70, 1.0);
    return mix(vec3(1.0, 0.68, 0.40), albedo / max(0.10, max(albedo.r, max(albedo.g, albedo.b))), 0.48);
}

float minimumEmission(int material) {
    if (material == MAT_RED_LIGHT) return 0.42;
    if (material == MAT_COOL_LIGHT || material == MAT_WARM_LIGHT) return 0.72;
    if (material == MAT_GLOWSTONE) return 0.82;
    if (isFlame(material)) return 0.86;
    return 0.0;
}

float surfaceEmission(int material, vec3 albedo, float vanilla) {
    if (material == MAT_MAGMA)
        return 0.49 * smoothstep(0.17, 0.88, albedo.r + 0.42 * albedo.g);
    if (material == MAT_LAVA)
        return 0.59 + 0.23 * smoothstep(0.18, 0.77, luminance(albedo));
    if (material == MAT_CRYING_OBSIDIAN)
        return 0.43 * smoothstep(0.065, 0.54, albedo.b - albedo.g);
    if (material == MAT_LANTERN)
        return 0.70 * smoothstep(0.20, 0.75, albedo.r - albedo.b * 0.60);
    if (material == MAT_SOUL_LANTERN)
        return 0.68 * smoothstep(0.15, 0.66, albedo.b - albedo.r * 0.68);
    return max(vanilla, minimumEmission(material));
}

vec3 surfaceGlow(int material, vec3 albedo, float emission) {
    if (material == MAT_MAGMA || material == MAT_LAVA || material == MAT_CRYING_OBSIDIAN)
        return albedo * (emission * (material == MAT_LAVA ? 2.32 : 1.71));
    if (material == MAT_LANTERN || material == MAT_SOUL_LANTERN)
        return albedo * (1.65 * emission);
    if (isFlame(material)) {
        float peak = max(albedo.r, max(albedo.g, albedo.b));
        vec3 heat;
        if (material == MAT_FIRE) {
            // Green relative to red separates gold and white texels from the orange rim.
            float hot = saturate(albedo.g / max(0.02, albedo.r));
            vec3 body = mix(vec3(1.0, 0.36, 0.081), vec3(1.0, 0.72, 0.34), smoothstep(0.043, 0.38, hot));
            heat = mix(body, vec3(1.0, 0.94, 0.74), smoothstep(0.35, 0.90, hot));
        } else {
            heat = mix(emitterTint(material, albedo), vec3(0.49, 0.90, 1.0), smoothstep(0.31, 0.94, peak));
        }
        return heat * emission * mix(0.13, 1.90, smoothstep(0.04, 0.91, peak));
    }
    if (material == MAT_GLOWSTONE) {
        float glow = smoothstep(0.055, 0.92, max(albedo.r, albedo.g));
        vec3 tint = mix(vec3(1.0, 0.61, 0.18), vec3(1.0, 0.78, 0.44), glow);
        return tint * (0.92 * glow * emission);
    }
    vec3 color = mix(emitterTint(material, albedo), albedo, 0.35);
    float mask = smoothstep(0.018, 0.47, max(albedo.r, max(albedo.g, albedo.b)));
    return color * (emission * emission * 2.3 * mask);
}

vec3 terrainAlbedo(int material, vec3 albedo) {
    float saturation = float(FOLIAGE_SATURATION) * 0.01;
    if (material == MAT_CHERRY_LEAVES) {
        float shade = max(0.0, albedo.r);
        vec3 blossom = vec3(shade * 0.82, min(albedo.g * 0.83, shade * 0.63),
                            min(shade * 0.79, max(albedo.b * 0.88, shade * 0.64)));
        return max(vec3(0.0), mix(vec3(luminance(blossom)), blossom, saturation));
    }
    if (material != MAT_SOIL && !isVegetation(material)) return albedo;
    float greenness = (albedo.g - max(albedo.r, albedo.b)) / max(0.035, albedo.g);
    float strength = smoothstep(0.10, 0.60, greenness);
    vec3 toned = mix(albedo, vec3(luminance(albedo)), 0.49 * strength) * (1.0 - 0.12 * strength);
    if (material == MAT_SOIL && strength <= 0.0) return toned;
    return max(vec3(0.0), mix(vec3(luminance(toned)), toned, saturation));
}

vec3 glassFilter(int material, vec3 albedo, bool viewRay) {
    if (material == MAT_TINTED_GLASS) return viewRay ? vec3(0.20, 0.18, 0.22) : vec3(0.0);
    if (material == MAT_GLASS) return vec3(0.97);
    vec3 transmission = vec3(0.018) + 0.905 * pow(clamp(albedo, 0.0, 1.0), vec3(0.68));
    if (viewRay) return mix(transmission, vec3(1.0), 0.29);
    return mix(vec3(luminance(transmission)), transmission, float(GLASS_LIGHT_COLOR) * 0.01);
}

vec2 encodeGlassSurface(vec3 tint, vec3 normal) {
    // These exact integers preserve tint and normal in the RGBA32F surface buffer.
    uint tintBits = packUnorm4x8(vec4(clamp(tint, 0.0, 1.0), 0.0));
    uvec2 normalBits = uvec2(round((encodeNormal(normal) * 0.5 + 0.5) * 4095.0));
    return vec2(float(tintBits), float(normalBits.x | (normalBits.y << 12u)));
}

void decodeGlassSurface(vec2 data, out vec3 albedo, out vec3 normal) {
    albedo = toLinear(unpackUnorm4x8(uint(data.x)).rgb);
    uint normalBits = uint(data.y);
    vec2 oct = vec2(normalBits & 4095u, normalBits >> 12u) * (2.0 / 4095.0) - 1.0;
    normal = decodeNormal(oct);
}

float reflectivityFor(int material) {
    switch (material) {
        case MAT_METAL:
        case MAT_FADED_METAL:
        case MAT_GLASS:
        case MAT_STAINED_GLASS:
        case MAT_TINTED_GLASS:
        case MAT_WATER:
        case MAT_POLISHED: return 1.0;
        case MAT_CRYING_OBSIDIAN: return 1.0;
        default: return 0.0;
    }
}

#endif
