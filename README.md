# IvoryWhite

[简体中文](README.zh-CN.md) · [Release notes](CHANGELOG.md)

IvoryWhite is an Iris shader pack for Minecraft Java Edition. It combines voxel lighting and screen-space reflections with soft directional shadows, volumetric clouds, light shafts in air and water, and stained-glass light transmission.

## Install

1. Install Iris for your Minecraft instance.
2. Build `IvoryWhite-0.2.1.zip` from source or check [Releases](https://github.com/ayr1k/IvoryWhite/releases) for published builds.
3. Copy the ZIP into the instance’s `shaderpacks` folder. Select it in **Video Settings → Shader Packs**.
4. Open **Shader Pack Settings** to adjust the image. You can start with a preset and then change individual effects.

The release targets Minecraft Java **26.3** with **Iris 1.11.7**. The pack uses Iris custom images and GLSL 4.30. Its voxel and screen-space effects run in shaders, so it does not require dedicated ray-tracing hardware. Voxy and Distant Horizons render paths are included.

## Shader Pack Settings

| Menu | Main controls |
| --- | --- |
| Lighting | Sun brightness and temperature, outdoor night fill, placed and held lights, stained-glass light color, voxel indirect light |
| Shadows | Shadow-map size, softness, opacity, sun disc and held-light shadows |
| Reflections and Wetness | Scene reflection ranges, wet surfaces and puddle coverage |
| Sky and Weather | Cloud cover and density, air light shafts, distance haze, precipitation, aurora and stars |
| Water | Wave strength, absorption, reflection, refraction, caustics and underwater light shafts |
| Foliage and Materials | Separate leaf and plant sway, canopy fill, plant saturation and stone relief |
| Camera and Color | Style and strength, exposure, contrast, shadow detail, highlight compression, bloom, saturation, global warmth and edge smoothing |
| Diagnostics | Render buffers and effect views for troubleshooting |

| Preset | Use |
| --- | --- |
| Performance | Reduces the shadow-map size and cloud samples, with lighter lighting and reflection paths |
| Balanced | Keeps all major effects and reduces sampling |
| High | Default quality with the sampling settings of 0.2.0 |
| Ultra | Uses higher shadow resolution and more samples |

Percentages generally use **100%** for the default. The English and Simplified Chinese menus include tooltips for the dependencies between settings.

### Choosing a look

- Under Lighting, set Sunlight Temperature from a warm 3200 K to a cool 9000 K. The default is 6000 K. Leaf transmission, stained glass and water reflections respond to sunlight. Global Warmth under Camera and Color also affects torches and night scenes.
- Natural, the default, opens up shaded areas and softens highlights. Cinematic adds contrast, cool shadows and warm highlights. Warm Film has softer contrast. Cool leans toward blue. Quality presets preserve these choices.
- For the 0.2.0 look, select Classic or set Style Strength to 0%. Keep sunlight at 6000 K and contrast, shadow detail and highlight compression at 100%. Previous manual grading controls still apply.

## Build from source

Run `python tools/build_pack.py` from a checkout with Python 3.10 or later. The pack is written to `dist/IvoryWhite-0.2.1.zip`. The GLSL and Iris configuration are shipped as source and can also be edited directly in the `shaders/` directory.

The checked-in shape table lets you build a pack without Minecraft installed. For changes to block geometry classification, see [regenerating the shape table](tools/README.md).

## License

Copyright (C) 2026 IvoryWhite contributors.

IvoryWhite is released under the GNU General Public License, version 2 only (`GPL-2.0-only`). See [LICENSE](LICENSE).
