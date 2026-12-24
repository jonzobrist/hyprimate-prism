# hyprimate-prism

Configurable N-sided 3D prism workspace transition shader package for [Hyprimate](https://github.com/JustinBacher/hyprimate) (OpenGL ES 3.0 / GLSL ES 3.00, manifest v2).

Supports any regular prism from 3 to 12 sides — including **hexagonal (6-sided)**, **pentagonal (5-sided)**, and classic **cube (4-sided)** — in both **solid outside** and **inside-out room** modes, with automatic viewport-fit camera retreat, pitch tilt, directional shading, and subtle facet rim highlights.

## Parameters

| Parameter | Type | Default (`effect.json`) | Range | Description |
| --- | --- | --- | --- | --- |
| `sides` | `int` | `6` | `3..12` | Number of prism faces (`6` = hexagonal, `5` = pentagonal, `4` = cube) |
| `variant` | `int` | `0` | `0..1` | `0` = solid outside prism, `1` = inside-out prism room |
| `tiltDegrees` | `float` | `10.0` | `-20.0..20.0` | Mid-transition pitch tilt in degrees |
| `zoom` | `float` | `0.38` | `0.0..1.0` | Extra camera pullback at transition midpoint |

A convenience manifest `inside-out.json` is also included with `variant: 1`, `tiltDegrees: 0.0`, and `zoom: 0.45`.

## Install

```bash
git clone https://github.com/jonzobrist/hyprimate-prism.git ~/.local/share/hyprimate/custom/prism
```

## Usage (Hyprland Lua config)

In `~/.config/hypr/looknfeel.lua` (inside `hl.config({ plugin = { hyprimate = { ... } } })`):

### Hexagonal prism (6 sides, solid)
```lua
workspace = {
  enabled = true,
  style = "cube",
  effect = "~/.local/share/hyprimate/custom/prism/effect.json",
  effect_duration = 650,
  effect_parameters = '{"sides":6,"variant":0,"tiltDegrees":10.0,"zoom":0.38}',
}
```

### Pentagonal prism (5 sides, solid)
```lua
workspace = {
  enabled = true,
  style = "cube",
  effect = "~/.local/share/hyprimate/custom/prism/effect.json",
  effect_duration = 650,
  effect_parameters = '{"sides":5,"variant":0,"tiltDegrees":10.0,"zoom":0.38}',
}
```

### Inside-out hexagonal room
```lua
workspace = {
  enabled = true,
  style = "cube",
  effect = "~/.local/share/hyprimate/custom/prism/inside-out.json",
  effect_duration = 650,
  effect_parameters = '{"sides":6,"variant":1,"tiltDegrees":0.0,"zoom":0.45}',
}
```

Reload Hyprland after editing:

```bash
hyprctl reload
```

## Uninstall

Remove `effect`, `effect_duration`, and `effect_parameters` from `plugin.hyprimate.workspace` in `~/.config/hypr/looknfeel.lua`, run `hyprctl reload`, and delete `~/.local/share/hyprimate/custom/prism`.

## License

Apache-2.0
