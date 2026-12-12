# SPDX-License-Identifier: GPL-2.0-only
from argparse import ArgumentParser
from hashlib import sha256
from pathlib import Path
import json
import re
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


ROOT = Path(__file__).resolve().parents[1]
SHADERS = ROOT / "shaders"
SOURCE_SUFFIXES = {".vsh", ".fsh", ".csh", ".glsl"}
DOCS = ("LICENSE", "README.md", "README.zh-CN.md", "CHANGELOG.md", "tools/README.md")


def properties(path):
    lines = path.read_text(encoding="utf-8").splitlines()
    entries = {}
    for line in lines:
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        key, value = line.split("=", 1)
        if key.strip() in entries:
            raise ValueError(f"Duplicate key in {path}: {key}")
        entries[key.strip()] = value.strip()
    return entries


def check_options(config):
    defines = re.compile(r"^#define (\w+)(?: (\S+) // \[([^\]]+)\])?$", re.MULTILINE)
    options = {}
    for name, default, values in defines.findall((SHADERS / "lib/options.glsl").read_text(encoding="utf-8")):
        if name == "IVORY_OPTIONS":
            continue
        allowed = values.split() if values else ["true", "false"]
        if default and default not in allowed:
            raise ValueError(f"{name} defaults to a value outside its range")
        options[name] = allowed

    screens = [item[1:-1] for item in config["screen"].split() if item.startswith("[") and item.endswith("]")]
    shown = [name for screen in screens for name in config[f"screen.{screen}"].split()]
    if set(shown) != set(options) or len(shown) != len(set(shown)):
        raise ValueError("Each shader option needs one entry in the settings menu")

    for slider in config["sliders"].split():
        if slider not in options or options[slider] == ["true", "false"]:
            raise ValueError(f"Slider needs a numerical option: {slider}")
    profiles = {key.removeprefix("profile."): config[key].split() for key in config if key.startswith("profile.")}
    for profile, entries in profiles.items():
        for entry in entries:
            name, separator, value = entry.partition(":")
            if not separator:
                value = "false" if name.startswith("!") else "true"
                name = name.removeprefix("!")
            if value not in options.get(name, ()):
                raise ValueError(f"Unexpected setting in {profile}: {entry}")

    for locale in ("en_us", "zh_cn"):
        labels = properties(SHADERS / "lang" / f"{locale}.lang")
        required = {f"option.{name}" for name in shown}
        required.update(f"option.{name}.comment" for name in shown)
        required.update(f"screen.{screen}" for screen in screens)
        required.update(f"profile.{profile}" for profile in profiles)
        for name, values in options.items():
            if name not in config["sliders"].split() and values != ["true", "false"]:
                required.update(f"value.{name}.{value}" for value in values)
        missing = required - labels.keys()
        if missing:
            raise ValueError(f"{locale} is missing: {', '.join(sorted(missing))}")


def check_shaders(files):
    for file in files:
        if file.suffix not in SOURCE_SUFFIXES:
            continue
        source = file.read_bytes()
        if source.startswith(b"\xef\xbb\xbf"):
            raise ValueError(f"Shader source uses a UTF-8 BOM: {file}")
        for include in re.findall(rb'^\s*#include "(/[^"]+)"', source, re.MULTILINE):
            target = SHADERS / include[1:].decode("ascii")
            if not target.is_file():
                raise ValueError(f"Missing include {target} in {file}")
        if file.suffix in {".fsh", ".vsh"}:
            partner = file.with_suffix(".fsh" if file.suffix == ".vsh" else ".vsh")
            if not partner.is_file():
                raise ValueError(f"Missing shader program partner: {partner}")

    config = properties(SHADERS / "shaders.properties")
    _, _, _, width, height, _, _ = config["customTexture.ivoryShapeTable"].split()
    if (SHADERS / "data/voxel-shapes.bin").stat().st_size != int(width) * int(height) * 8:
        raise ValueError("Voxel shape table size does not match its configured dimensions")
    voxy = json.loads((SHADERS / "voxy.json").read_text(encoding="utf-8"))
    if (voxy["opaqueDrawBuffers"] != [0, 1, 2, 6] or voxy["translucentDrawBuffers"] != [3, 4]
            or voxy["excludeLodsFromVanillaDepth"] is not True):
        raise ValueError("Voxy attachment configuration differs from the shader pack")
    check_options(config)


def main():
    parser = ArgumentParser(description="Build the IvoryWhite Iris ZIP.")
    parser.add_argument("output", nargs="?", type=Path, default=ROOT / "dist/IvoryWhite-0.2.1.zip")
    output = parser.parse_args().output
    shaders = sorted(file for file in SHADERS.rglob("*") if file.is_file())
    check_shaders(shaders)
    files = sorted([*(ROOT / name for name in DOCS), *shaders])

    output.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(output, "w", ZIP_DEFLATED, compresslevel=9) as archive:
        for file in files:
            name = file.relative_to(ROOT).as_posix()
            meta = ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            meta.compress_type = ZIP_DEFLATED
            data = file.read_bytes() if file.suffix == ".bin" else file.read_bytes().replace(b"\r\n", b"\n")
            archive.writestr(meta, data, compresslevel=9)
    with ZipFile(output) as archive:
        bad_file = archive.testzip()
        if bad_file is not None:
            raise ValueError(f"ZIP validation failed: {bad_file}")
    print(f"{output.resolve()} ({len(files)} files)")
    print(f"SHA-256 {sha256(output.read_bytes()).hexdigest()}")


if __name__ == "__main__":
    main()
