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

## Quick install: Compiz-style Omarchy setup

`install.sh` sets up the whole Compiz-style stack on an Omarchy / Hyprland (Lua config) machine and wires this prism shader in as the workspace transition:

- **Hyprimate** (pinned to commit `85857934`): built and installed to `~/.local/lib/hyprimate.so`, with cloth wobbly windows and paper-crumple open/close effects. Skipped if already installed, unless `--rebuild`.
- **hyprimate-prism**: `effect.json`, `inside-out.json`, `prism.vert`, `prism.frag` copied to `~/.local/share/hyprimate/custom/prism/`.
- **hyprexpo** workspace overview (x86_64 only, pinned to `d54a70d`): best-effort; a failed build only warns.
- **Omarchy Customizer** (`kamradsmeshnyavy.customizer`) via `omarchy plugin add ... --enable --yes`, bound to `SUPER + ALT + SHIFT + C` unless that shortcut is already bound.
- Look and feel: rounding 10, blur, soft shadows, slight translucency, built-in Hyprland wobble off.

```bash
curl -fsSL https://raw.githubusercontent.com/jonzobrist/hyprimate-prism/main/install.sh | bash
```

Or from a clone:

```bash
git clone https://github.com/jonzobrist/hyprimate-prism.git && cd hyprimate-prism
./install.sh --dry-run     # preview
./install.sh               # 6-sided hex prism
./install.sh --sides 5 --inside-out
```

Pass flags through the pipe with `bash -s --`, e.g. `curl -fsSL .../install.sh | bash -s -- --sides 5`.

Everything installs into your home directory. `sudo` is only used with `--install-deps`. Before editing, the script backs up `~/.config/hypr` (and `~/.config/omarchy` if present) to `~/backups/omarchy-compiz-<YYYYMMDD-HHMMSS>/`. Config edits live in managed blocks delimited by `-- >>> hyprimate-prism-compiz >>>` and `-- <<< hyprimate-prism-compiz <<<`, so re-running updates them in place without duplicates. In a live Hyprland session it loads the plugins, reloads, and checks `hyprctl configerrors`; if Hyprland reports errors it restores `~/.config/hypr` from the backup, reloads, and exits non-zero.

| Flag | Effect |
| --- | --- |
| `--sides N` | Prism faces, 3–12 (default 6; 5 = pentagonal, 4 = cube) |
| `--inside-out` | Inside-out prism room (`inside-out.json`, variant 1; default tilt 0, zoom 0.45) |
| `--tilt DEG` | Mid-transition pitch tilt, -20..20 (default 10 solid, 0 inside-out) |
| `--zoom FLOAT` | Extra camera pullback, 0..1 (default 0.38 solid, 0.45 inside-out) |
| `--no-expo` | Skip hyprexpo |
| `--no-customizer` | Skip Omarchy Customizer and its keybinding |
| `--rebuild` | Rebuild Hyprimate (and hyprexpo) even if already installed |
| `--install-deps` | Install build dependencies with `pacman` (uses sudo) |
| `--dry-run` | Show what would happen; change nothing |
| `--uninstall` | Remove the managed blocks, unload the plugins, reload Hyprland |
| `-h`, `--help` | Show help |

Environment: `HYPRIMATE_REF` and `HYPREXPO_REF` override the pinned commits.

### x86_64 vs aarch64

- **x86_64** (e.g. thoth): Hyprimate, the prism shader, hyprexpo, and Omarchy Customizer. hyprexpo is loaded at login alongside Hyprimate.
- **aarch64** (e.g. bubbles, Apple Silicon): hyprexpo is skipped automatically. Hyprland 0.57.x supports the function hooks it needs on x86-64 only, so it cannot load on ARM. Everything else is installed.

Hyprimate needs a C++26 compiler (GCC 16+ or Clang 19+), CMake, Ninja, and Hyprland headers. Build dependencies: `git cmake ninja pkgconf gcc libpng nlohmann-json`. The script also needs `python3` to edit the managed config blocks.

### Undo

```bash
./install.sh --uninstall
# or, piped:
curl -fsSL https://raw.githubusercontent.com/jonzobrist/hyprimate-prism/main/install.sh | bash -s -- --uninstall
```

`--uninstall` strips the managed blocks byte-exactly, unloads `hyprimate.so` / `hyprexpo.so` if loaded, and reloads Hyprland. It leaves the plugin binaries, the prism shaders, and Omarchy Customizer installed. You can also copy the files back from the backup directory.

## Shader package

### Manual install (shader only)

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

## Uninstall (manual shader install)

If you used `install.sh`, run `install.sh --uninstall` instead (see above).

Remove `effect`, `effect_duration`, and `effect_parameters` from `plugin.hyprimate.workspace` in `~/.config/hypr/looknfeel.lua`, run `hyprctl reload`, and delete `~/.local/share/hyprimate/custom/prism`.

## License

Apache-2.0
