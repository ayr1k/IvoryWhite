# SPDX-License-Identifier: GPL-2.0-only
from argparse import ArgumentParser
from collections import Counter, defaultdict
from functools import cache
from itertools import product
from pathlib import Path
from zipfile import ZipFile
import json
import re
import struct


SHAPE_FIRST_ID = 12000
NO_VOXEL_FIRST = 11040
STATE = re.compile(r"Block\{([^}]+)\}(?:\[([^]]+)\])?\Z")
parser = ArgumentParser(description="Generate IvoryWhite's block rules and voxel shape table.")
parser.add_argument("--minecraft", type=Path, required=True, help="Path to the installed Minecraft Java 26.3 client JAR.")
parser.add_argument("--audit", type=Path, required=True, help="Block outline TSV produced by ShapeAudit.java.")
parser.add_argument("--shaders", type=Path, required=True, help="Path to the pack's shaders directory.")
args = parser.parse_args()
ROOT = args.shaders
MINECRAFT = ZipFile(args.minecraft)
SPECIAL_MATERIALS = {
    "minecraft:cherry_leaves": 20,
    "minecraft:fire": 21,
    "minecraft:soul_fire": 22,
    "minecraft:glowstone": 23,
    "minecraft:kelp": 25,
    "minecraft:kelp_plant": 25,
    "minecraft:seagrass": 25,
    "minecraft:tall_seagrass": 25,
}
BILLBOARD_MODELS = {"cross", "tinted_cross", "template_seagrass", "crop", "tinted_crop"}
TALL_PLANTS = {"large_fern", "lilac", "peony", "rose_bush", "sunflower", "tall_grass"}
STATIC_CROSS_PLANTS = {"minecraft:sugar_cane", "minecraft:bamboo_sapling"}


def parse_properties(parts):
    return tuple(sorted(tuple(part.split("=", 1)) for part in parts if part))


def legacy_rules():
    active = defaultdict(list)
    rules = Path(__file__).with_name("material-rules.properties")
    for line in rules.read_text(encoding="utf-8").splitlines():
        if not line.startswith("block."):
            continue
        key, value = line.split("=", 1)
        material = int(key.split(".")[1]) - 10000
        for token in value.split():
            namespace, name, *states = token.split(":")
            active[f"{namespace}:{name}"].append((parse_properties(states), material))
    return active


def clip_boxes(raw):
    boxes = []
    for box in raw.strip(";").split(";"):
        if not box:
            continue
        bounds = tuple(max(0, min(256, int(v))) for v in box.strip(",").split(","))
        if all(bounds[axis] < bounds[axis + 3] for axis in range(3)):
            boxes.append(bounds)
    return tuple(sorted(set(boxes)))


def minimal_rules(states):
    rules = dict(states)
    for property_name in sorted({key for state in rules for key, value in state}):
        reduced = {}
        for state, shape in rules.items():
            key = tuple(pair for pair in state if pair[0] != property_name)
            if key in reduced and reduced[key] != shape:
                break
            reduced[key] = shape
        else:
            rules = reduced
    return rules


def block_token(name, properties):
    return ":".join([name, *(f"{k}={v}" for k, v in properties)])


def packed_xyz(point):
    x, y, z = point
    return x | (y << 9) | (z << 18)


@cache
def asset_json(folder, name):
    namespace, _, path = name.rpartition(":")
    try:
        return json.loads(MINECRAFT.read(f"assets/{namespace or 'minecraft'}/{folder}/{path or name}.json"))
    except KeyError:
        return {}


@cache
def elements(model_name):
    model = asset_json("models", model_name)
    if "elements" in model:
        return model["elements"]
    return elements(model["parent"]) if "parent" in model else None


def matches(condition, values):
    return all(any(matches(item, values) for item in wanted) if key == "OR"
               else all(matches(item, values) for item in wanted) if key == "AND"
               else values.get(key) in str(wanted).split("|")
               for key, wanted in condition.items())


def model_rotation(point, x_angle, y_angle):
    x, y, z = (value - 8 for value in point)
    for _ in range((x_angle // 90) % 4):
        y, z = z, -y
    for _ in range((y_angle // 90) % 4):
        x, z = -z, x
    return x + 8, y + 8, z + 8


@cache
def variant_boxes(model_name, x_angle, y_angle):
    mesh = elements(model_name)
    if mesh is None or x_angle % 90 or y_angle % 90:
        return None
    result = []
    for element in mesh:
        if any(a == b for a, b in zip(element["from"], element["to"])):
            continue
        if element.get("rotation", {}).get("angle", 0):
            return None
        first = model_rotation(element["from"], x_angle, y_angle)
        second = model_rotation(element["to"], x_angle, y_angle)
        lo, hi = (tuple(max(0, min(256, round(p * 16))) for p in map(order, zip(first, second)))
                  for order in (min, max))
        if all(a < b for a, b in zip(lo, hi)):
            result.append(lo + hi)
    return tuple(sorted(set(result)))


def selected_models(name, values):
    model = asset_json("blockstates", name)
    choices = []
    for variant, options in model.get("variants", {}).items():
        if matches(dict(parse_properties(variant.split(","))), values):
            choices.append(options)
            break
    choices.extend(part["apply"] for part in model.get("multipart", []) if matches(part.get("when", {}), values))
    return [options if isinstance(options, list) else [options] for options in choices]


@cache
def is_billboard(model_name):
    if model_name.rsplit("/", 1)[-1] in BILLBOARD_MODELS:
        return True
    model = asset_json("models", model_name)
    return "parent" in model and is_billboard(model["parent"])


def model_boxes(choices):
    if not choices:
        return None
    result = set()
    for variants in choices:
        bounds = {variant_boxes(option["model"], option.get("x", 0), option.get("y", 0)) for option in variants}
        if len(bounds) != 1 or None in bounds:
            return None
        result.update(bounds.pop())
    return tuple(sorted(result))


def covers_cube(boxes):
    if (0, 0, 0, 256, 256, 256) in boxes:
        return True
    edges = [sorted({0, 256, *(box[axis] for box in boxes), *(box[axis + 3] for box in boxes)})
             for axis in range(3)]
    centers = [[(a + b) / 2 for a, b in zip(axis, axis[1:])] for axis in edges]
    return all(any(all(box[axis] <= point[axis] <= box[axis + 3] for axis in range(3)) for box in boxes)
               for point in product(*centers))


legacy = legacy_rules()
states_by_block = defaultdict(list)
audit = defaultdict(Counter)
for line in args.audit.read_text(encoding="utf-8").splitlines():
    descriptor, render_type, _, raw_shape = line.split("\t")
    name, raw_properties = STATE.fullmatch(descriptor).groups()
    properties = parse_properties((raw_properties or "").split(","))
    assigned = dict(properties)
    material = next((material for conditions, material in legacy.get(name, ())
                     if all(assigned.get(k) == v for k, v in conditions)), 0)
    if name.endswith("_leaves") and not material:
        material = 8
    material = SPECIAL_MATERIALS.get(name, material)
    choices = selected_models(name, assigned) if render_type == "MODEL" else []
    if material in {0, 13, 15} and choices and all(
        is_billboard(option["model"]) for variants in choices for option in variants
    ):
        material = 24
    excluded = material in {4, 5, 8, 15, 16, 20, 21, 22, 24, 25}
    decorative = material == 13 and name not in {"minecraft:iron_bars", "minecraft:iron_chain", "minecraft:chain"}
    if name.removeprefix("minecraft:") in TALL_PLANTS and "half" in assigned:
        if assigned["half"] == "lower":
            entry = 10026
        else:
            entry = 10028 if name == "minecraft:sunflower" else 10027
        audit[name]["billboard_states" if material == 24 else "geometry_or_material_only"] += 1
    elif name in STATIC_CROSS_PLANTS:
        entry = 10029
        audit[name]["billboard_states"] += 1
    elif name == "minecraft:tinted_glass":
        entry = 10030
        audit[name]["full_states"] += 1
    elif name.endswith("_stained_glass"):
        entry = 10031
        audit[name]["full_states"] += 1
    elif name == "minecraft:glass_pane" or name.endswith("_stained_glass_pane"):
        entry = (4 if name == "minecraft:glass_pane" else 27, clip_boxes(raw_shape))
        audit[name]["sub_block_states"] += 1
    elif excluded or decorative:
        entry = material + 10000
        audit[name]["billboard_states" if material in {24, 25} else "geometry_or_material_only"] += 1
    elif render_type != "MODEL":
        entry = NO_VOXEL_FIRST + material
        audit[name]["geometry_or_material_only"] += 1
    else:
        rendered = model_boxes(choices)
        visual = rendered if raw_shape == "full" or name.endswith("_fence") or rendered == () else None
        full = raw_shape == "full" and (visual is None or covers_cube(visual))
        if full:
            entry = material + 10000
            audit[name]["full_states"] += 1
        else:
            boxes = visual if visual is not None else clip_boxes(raw_shape)
            entry = (material, boxes) if boxes else NO_VOXEL_FIRST + material
            audit[name]["sub_block_states" if boxes else "geometry_or_material_only"] += 1
    states_by_block[name].append((properties, entry))

shapes = sorted({entry for states in states_by_block.values() for _, entry in states if isinstance(entry, tuple)})
shader_ids = {shape: SHAPE_FIRST_ID + index for index, shape in enumerate(shapes)}
assert SHAPE_FIRST_ID + len(shapes) < 32768
mapped = defaultdict(list)
for name, states in sorted(states_by_block.items()):
    rules = minimal_rules(states)
    for properties, entry in sorted(rules.items()):
        block_id = shader_ids[entry] if isinstance(entry, tuple) else entry
        mapped[block_id].append(block_token(name, properties))
for name, entries in sorted(legacy.items()):
    if name not in states_by_block:
        for conditions, material in entries:
            mapped[10000 + material].append(block_token(name, conditions))

lines = ["# Generated from Minecraft Java 26.3 block outlines."]
continued_line = " " + chr(92) + "\n    "
for block_id, entries in sorted(mapped.items()):
    groups = [" ".join(entries[i:i + 16]) for i in range(0, len(entries), 16)]
    lines.append(f"block.{block_id}=" + continued_line.join(groups))
(ROOT / "block.properties").write_text("\n".join(lines) + "\n", encoding="ascii", newline="\n")

limits = []
for material in sorted({material for material, _ in shapes if material}, reverse=True):
    first = next(index for index, (kind, _) in enumerate(shapes) if kind == material)
    limits.append(f"    if (blockId >= {SHAPE_FIRST_ID + first}) return {material};")
header = ["#ifndef IVORY_SHAPE_MATERIALS", "#define IVORY_SHAPE_MATERIALS", "",
          f"const int FIRST_SHAPED_BLOCK = {SHAPE_FIRST_ID};",
          f"const int AFTER_SHAPED_BLOCK = {SHAPE_FIRST_ID + len(shapes)};",
          f"const int FIRST_NO_VOXEL_BLOCK = {NO_VOXEL_FIRST};",
          f"const int AFTER_NO_VOXEL_BLOCK = {NO_VOXEL_FIRST + 26};", "",
          "int voxelShapeId(int blockId) {",
          "    return blockId >= FIRST_SHAPED_BLOCK && blockId < AFTER_SHAPED_BLOCK",
          "        ? blockId - FIRST_SHAPED_BLOCK + 1 : 0;", "}", "",
          "int shapedMaterial(int blockId) {", *limits, "    return 0;", "}", "", "#endif", ""]
(ROOT / "lib/shape_materials.glsl").write_text("\n".join(header), encoding="ascii", newline="\n")

stride = 1 + max(len(boxes) for _, boxes in shapes)
height = len(shapes) + 1
target = ROOT / "data/voxel-shapes.bin"
target.parent.mkdir(exist_ok=True)
with target.open("wb") as table:
    table.write(bytes(stride * 8))
    for _, boxes in shapes:
        table.write(struct.pack("<2I", len(boxes), 0))
        for box in boxes:
            table.write(struct.pack("<2I", packed_xyz(box[:3]), packed_xyz(box[3:])))
        table.write(bytes((stride - 1 - len(boxes)) * 8))
assert target.stat().st_size == stride * height * 8

settings = ROOT / "shaders.properties"
entries = [line for line in settings.read_text(encoding="utf-8").splitlines()
           if not line.startswith("customTexture.ivoryShapeTable=")]
entries.append(f"customTexture.ivoryShapeTable=data/voxel-shapes.bin TEXTURE_2D RG32UI {stride} {height} RG_INTEGER UNSIGNED_INT")
settings.write_text("\n".join(entries) + "\n", encoding="ascii", newline="\n")

MINECRAFT.close()

counts = sum(audit.values(), Counter())
print(f"{len(states_by_block)} block types, {sum(len(states) for states in states_by_block.values())} states")
print(f"{sum(bool(item['sub_block_states']) for item in audit.values())} partial block types, {len(shapes)} shape rows")
print(counts, f"{stride}x{height} atlas")
