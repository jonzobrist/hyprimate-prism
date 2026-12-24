#!/usr/bin/env bash
# hyprimate-prism: Compiz-style Omarchy / Hyprland setup
#
# Installs Hyprimate (3D workspace transitions, cloth wobble, paper-crumple
# open/close), the hyprimate-prism N-sided prism workspace shader, hyprexpo
# (x86_64 only), and Omarchy Customizer, then wires them into the Hyprland Lua
# config through clearly delimited managed blocks.
#
# Works from a git clone (./install.sh) and piped:
#   curl -fsSL https://raw.githubusercontent.com/jonzobrist/hyprimate-prism/main/install.sh | bash -s -- ...
# Default install is user-space only: no sudo unless --install-deps is passed.

set -euo pipefail

PRISM_REPO="https://github.com/jonzobrist/hyprimate-prism.git"
HYPRIMATE_REPO="https://github.com/JustinBacher/hyprimate.git"
HYPRIMATE_REF="${HYPRIMATE_REF:-85857934}"   # commit verified on bubbles, 24 Dec 2026
HYPREXPO_REPO="https://github.com/sandwichfarm/hyprexpo.git"
HYPREXPO_REF="${HYPREXPO_REF:-d54a70d}"      # hyprpm pin for Hyprland 0.57.0-0.57.2
CUSTOMIZER_REPO="https://github.com/KamradSmeshnyavy/omarchy-customizer"
CUSTOMIZER_ID="kamradsmeshnyavy.customizer"

MARK_BEGIN="-- >>> hyprimate-prism-compiz >>>"
MARK_END="-- <<< hyprimate-prism-compiz <<<"
PAD_MARK="-- hyprimate-prism-compiz: preceding newline added"

CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
CACHE_DIR="$CACHE_HOME/hyprimate-prism"
LIB_DIR="$HOME/.local/lib"
HYPRIMATE_SO="$LIB_DIR/hyprimate.so"
HYPREXPO_SO="$LIB_DIR/hyprexpo.so"
PRISM_DIR="$HOME/.local/share/hyprimate/custom/prism"
# shellcheck disable=SC2088  # "~" is expanded by Hyprland, written literally
PRISM_CFG="~/.local/share/hyprimate/custom/prism"
HYPR_DIR="$HOME/.config/hypr"
OMARCHY_CFG="$HOME/.config/omarchy"
LOOKNFEEL="$HYPR_DIR/looknfeel.lua"
AUTOSTART="$HYPR_DIR/autostart.lua"
BINDINGS="$HYPR_DIR/bindings.lua"
CUSTOMIZER_KEY="SUPER + ALT + SHIFT + C"

SIDES=6
INSIDE_OUT=0
TILT=""
ZOOM=""
NO_EXPO=0
NO_CUSTOMIZER=0
REBUILD=0
INSTALL_DEPS=0
DRY_RUN=0
UNINSTALL=0

ARCH="$(uname -m)"
BACKUP=""
EXPO_INSTALLED=0
WARNINGS=()

log()  { printf '==> %s\n' "$*"; }
info() { printf '    %s\n' "$*"; }
warn() { printf 'WARN: %s\n' "$*" >&2; WARNINGS+=("$*"); }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
hyprimate-prism install.sh - Compiz-style Omarchy / Hyprland setup

Usage:
  ./install.sh [options]
  curl -fsSL https://raw.githubusercontent.com/jonzobrist/hyprimate-prism/main/install.sh | bash -s -- [options]

Installs Hyprimate, the hyprimate-prism N-sided prism workspace shader, hyprexpo
(x86_64 only), and Omarchy Customizer, then adds managed blocks to
~/.config/hypr/{looknfeel,autostart,bindings}.lua. Everything is installed into
your home directory; sudo is only used with --install-deps.

Options:
  --sides N         Prism faces, 3-12 (default 6 = hexagonal; 5 = pentagonal; 4 = cube)
  --inside-out      Inside-out prism room (variant 1, inside-out.json; default tilt 0, zoom 0.45)
  --tilt DEG        Mid-transition pitch tilt, -20..20 (default 10 solid, 0 inside-out)
  --zoom FLOAT      Extra camera pullback, 0..1 (default 0.38 solid, 0.45 inside-out)
  --no-expo         Do not build/install hyprexpo (x86_64 only anyway)
  --no-customizer   Do not install Omarchy Customizer or add its keybinding
  --rebuild         Rebuild Hyprimate even if ~/.local/lib/hyprimate.so exists
  --install-deps    Install build dependencies with pacman (uses sudo)
  --dry-run         Show what would be done; change nothing
  --uninstall       Remove the managed blocks, unload the plugins, reload Hyprland
  -h, --help        Show this help

Environment:
  HYPRIMATE_REF     Hyprimate commit to build (default 85857934)
  HYPREXPO_REF      hyprexpo commit to build (default d54a70d)
EOF
}

# ---------------------------------------------------------------- arguments

need_val() { [[ $# -ge 2 ]] || die "$1 needs a value (see --help)"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --sides) need_val "$@"; SIDES="$2"; shift ;;
    --sides=*) SIDES="${1#*=}" ;;
    --inside-out) INSIDE_OUT=1 ;;
    --tilt) need_val "$@"; TILT="$2"; shift ;;
    --tilt=*) TILT="${1#*=}" ;;
    --zoom) need_val "$@"; ZOOM="$2"; shift ;;
    --zoom=*) ZOOM="${1#*=}" ;;
    --no-expo) NO_EXPO=1 ;;
    --no-customizer) NO_CUSTOMIZER=1 ;;
    --rebuild) REBUILD=1 ;;
    --install-deps) INSTALL_DEPS=1 ;;
    --dry-run) DRY_RUN=1 ;;
    --uninstall) UNINSTALL=1 ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; die "unknown option: $1" ;;
  esac
  shift
done

is_num() { [[ "$1" =~ ^-?([0-9]+(\.[0-9]*)?|\.[0-9]+)$ ]]; }
# normalise a float to at least one decimal: 10 -> 10.0, .5 -> 0.5, -3 -> -3.0
fmt_float() {
  local v="$1"
  [[ "$v" == .* ]] && v="0$v"
  [[ "$v" == -.* ]] && v="-0${v#-}"
  [[ "$v" == *.* ]] || v="$v.0"
  printf '%s' "$v"
}

if ! [[ "$SIDES" =~ ^[0-9]+$ ]] || (( SIDES < 3 || SIDES > 12 )); then
  die "--sides must be an integer from 3 to 12 (got '$SIDES')"
fi
if [[ -z "$TILT" ]]; then if (( INSIDE_OUT )); then TILT=0; else TILT=10; fi; fi
if [[ -z "$ZOOM" ]]; then if (( INSIDE_OUT )); then ZOOM=0.45; else ZOOM=0.38; fi; fi
is_num "$TILT" || die "--tilt must be a number (got '$TILT')"
is_num "$ZOOM" || die "--zoom must be a number (got '$ZOOM')"
awk -v t="$TILT" 'BEGIN { exit !(t >= -20 && t <= 20) }' || die "--tilt must be between -20 and 20 (got '$TILT')"
awk -v z="$ZOOM" 'BEGIN { exit !(z >= 0 && z <= 1) }' || die "--zoom must be between 0 and 1 (got '$ZOOM')"
TILT="$(fmt_float "$TILT")"
ZOOM="$(fmt_float "$ZOOM")"

VARIANT=0
EFFECT_FILE="effect.json"
if (( INSIDE_OUT )); then VARIANT=1; EFFECT_FILE="inside-out.json"; fi

# ---------------------------------------------------------------- helpers

run() {
  if (( DRY_RUN )); then
    printf '    [dry-run] %s\n' "$*"
  else
    "$@"
  fi
}

have() { command -v "$1" >/dev/null 2>&1; }

# Managed-block editing is done in python3 so byte-exact restore is reliable
# (missing trailing newlines, trailing blank lines, symlinked dotfiles).
PYBLOCK=$(cat <<'PYEOF'
import os, sys

op, path, begin, end, pad = sys.argv[1:6]
NL = b"\n"

def is_marker(line, marker):
    return line.rstrip(b"\r") == marker.encode()

def strip(data):
    """Return (base, blocks_found)."""
    lines = data.split(NL)
    # Reconstruct: element i is followed by NL unless it is the last element
    # and data did not end with NL.
    out = []  # list of (bytes, had_nl)
    n = len(lines)
    found = 0
    i = 0
    while i < n:
        line = lines[i]
        had_nl = not (i == n - 1)
        if is_marker(line, begin):
            j = i + 1
            while j < n and not is_marker(lines[j], end):
                if is_marker(lines[j], begin):
                    sys.exit(3)
                j += 1
            if j >= n:
                sys.exit(3)
            padded = any(is_marker(lines[k], pad) for k in range(i + 1, j))
            if padded:
                if not out:
                    sys.exit(3)
                prev, prev_nl = out[-1]
                if not prev_nl:
                    sys.exit(3)
                out[-1] = (prev, False)
            found += 1
            i = j + 1
            continue
        if is_marker(line, end):
            sys.exit(3)
        out.append((line, had_nl))
        i += 1
    base = b"".join(b + (NL if h else b"") for b, h in out)
    return base, found

real = os.path.realpath(path)
exists = os.path.lexists(real)
data = b""
if exists:
    with open(real, "rb") as fh:
        data = fh.read()
try:
    base, found = strip(data)
except SystemExit:
    sys.stderr.write("ERROR: malformed managed block in %s (unmatched markers); fix it by hand\n" % path)
    sys.exit(3)

if op == "strip":
    sys.stdout.buffer.write(base)
elif op == "has":
    sys.exit(0 if found else 1)
elif op == "set":
    block = sys.stdin.buffer.read().strip(NL)
    addpad = len(base) > 0 and not base.endswith(NL)
    parts = []
    if base:
        parts.append(base)
        if addpad:
            parts.append(NL)
    parts.append(begin.encode() + NL)
    if addpad:
        parts.append(pad.encode() + NL)
    if block:
        parts.append(block + NL)
    parts.append(end.encode() + NL)
    os.makedirs(os.path.dirname(real) or ".", exist_ok=True)
    with open(real, "wb") as fh:
        fh.write(b"".join(parts))
elif op == "remove":
    if found and exists:
        with open(real, "wb") as fh:
            fh.write(base)
else:
    sys.exit(2)
PYEOF
)

pyblock() { python3 -c "$PYBLOCK" "$1" "$2" "$MARK_BEGIN" "$MARK_END" "$PAD_MARK"; }

has_block() { [[ -f "$1" ]] && pyblock has "$1"; }

# Append BLOCK (stdin) to FILE as a managed block, replacing any existing one.
set_block() { pyblock set "$1"; }

remove_block() {
  local f="$1"
  has_block "$f" || return 0
  pyblock remove "$f"
  info "removed managed block from $f"
}

live_session() { [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && have hyprctl; }

plugin_loaded() { # name without .so; hyprctl plugin list prints plugin names/paths
  hyprctl plugin list 2>/dev/null | grep -q -- "$1"
}

make_backup() {
  local ts
  ts="$(date +%Y%m%d-%H%M%S)"
  BACKUP="$HOME/backups/omarchy-compiz-$ts"
  local i=1
  while [[ -e "$BACKUP" ]]; do BACKUP="$HOME/backups/omarchy-compiz-$ts-$i"; i=$((i + 1)); done
  if (( DRY_RUN )); then info "[dry-run] would back up $HYPR_DIR to $BACKUP/"; return 0; fi
  mkdir -p "$BACKUP"
  if [[ -d "$HYPR_DIR" ]]; then cp -a "$HYPR_DIR" "$BACKUP/hypr"; else : > "$BACKUP/hypr.absent"; fi
  if [[ -d "$OMARCHY_CFG" ]]; then cp -a "$OMARCHY_CFG" "$BACKUP/omarchy"; fi
  for f in looknfeel autostart bindings; do
    [[ -f "$HYPR_DIR/$f.lua" ]] || : > "$BACKUP/$f.lua.absent"
  done
  log "Backup: $BACKUP/"
}

restore_hypr() {
  [[ -n "$BACKUP" && -d "$BACKUP" ]] || { warn "no backup to restore from"; return 1; }
  if [[ -f "$BACKUP/hypr.absent" ]]; then
    rm -rf "$HYPR_DIR"
  else
    rm -rf "$HYPR_DIR"
    cp -a "$BACKUP/hypr" "$HYPR_DIR"
  fi
  if [[ -d "$BACKUP/omarchy" ]]; then
    rm -rf "$OMARCHY_CFG"
    cp -a "$BACKUP/omarchy" "$OMARCHY_CFG"
  fi
}

# ---------------------------------------------------------------- uninstall

do_uninstall() {
  log "Uninstalling hyprimate-prism Compiz setup"
  local found=0 f
  for f in "$LOOKNFEEL" "$AUTOSTART" "$BINDINGS"; do has_block "$f" && found=1; done
  if (( ! found )); then info "no managed blocks found in $HYPR_DIR"; fi
  if (( DRY_RUN )); then
    for f in "$LOOKNFEEL" "$AUTOSTART" "$BINDINGS"; do has_block "$f" && info "[dry-run] would remove managed block from $f"; done
    info "[dry-run] would unload hyprimate/hyprexpo and reload Hyprland if in a live session"
    return 0
  fi
  make_backup
  for f in "$LOOKNFEEL" "$AUTOSTART" "$BINDINGS"; do remove_block "$f"; done
  for f in looknfeel autostart bindings; do
    if [[ -f "$BACKUP/$f.lua.absent" && -f "$HYPR_DIR/$f.lua" && ! -s "$HYPR_DIR/$f.lua" ]]; then
      rm -f "$HYPR_DIR/$f.lua"
      info "removed $HYPR_DIR/$f.lua (it did not exist before install)"
    fi
  done
  if live_session; then
    local so
    for so in "$HYPREXPO_SO" "$HYPRIMATE_SO"; do
      if [[ -f "$so" ]] && plugin_loaded "$(basename "$so" .so)"; then
        hyprctl plugin unload "$so" >/dev/null 2>&1 || warn "could not unload $so"
      fi
    done
    hyprctl reload >/dev/null || warn "hyprctl reload failed"
    local errs
    errs="$(hyprctl configerrors 2>&1 || true)"
    if [[ -n "${errs//[[:space:]]/}" ]]; then
      warn "hyprctl configerrors after uninstall:"; printf '%s\n' "$errs" >&2
    else
      info "Hyprland reloaded, no config errors"
    fi
  else
    info "not in a live Hyprland session; plugins unload at next logout"
  fi
  log "Done. Plugin binaries and the prism shaders were left in place:"
  info "$HYPRIMATE_SO, $HYPREXPO_SO, $PRISM_DIR"
  info "Omarchy Customizer was left installed (remove with: omarchy plugin remove $CUSTOMIZER_ID)"
}

# ---------------------------------------------------------------- install steps

install_deps() {
  (( INSTALL_DEPS )) || return 0
  have pacman || { warn "--install-deps: pacman not found; install build dependencies yourself"; return 0; }
  log "Installing build dependencies (pacman)"
  run sudo pacman -S --needed --noconfirm git cmake ninja pkgconf gcc libpng nlohmann-json hyprland
}

check_build_tools() {
  local missing=() t
  for t in git cmake ninja pkg-config; do have "$t" || missing+=("$t"); done
  if (( ${#missing[@]} )); then
    die "missing build tools: ${missing[*]} (re-run with --install-deps, or install: git cmake ninja pkgconf gcc libpng nlohmann-json)"
  fi
}

sync_repo() { # url dir ref
  local url="$1" dir="$2" ref="$3"
  if [[ -d "$dir/.git" ]]; then
    git -C "$dir" fetch --quiet --tags origin || warn "fetch failed for $url; using cached checkout"
  else
    rm -rf "$dir"
    mkdir -p "$(dirname "$dir")"
    git clone --quiet "$url" "$dir"
  fi
  git -C "$dir" checkout --quiet --detach "$ref"
  git -C "$dir" submodule update --init --recursive --quiet 2>/dev/null || true
}

build_hyprimate() {
  if [[ -f "$HYPRIMATE_SO" ]] && (( ! REBUILD )); then
    log "Hyprimate already installed at $HYPRIMATE_SO (use --rebuild to rebuild)"
    return 0
  fi
  log "Building Hyprimate ($HYPRIMATE_REF)"
  if (( DRY_RUN )); then info "[dry-run] would clone $HYPRIMATE_REPO, build and install to $HYPRIMATE_SO"; return 0; fi
  check_build_tools
  local src="$CACHE_DIR/hyprimate"
  sync_repo "$HYPRIMATE_REPO" "$src" "$HYPRIMATE_REF"
  cmake -S "$src" -B "$src/build" -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo -DBUILD_TESTING=OFF \
    -DCMAKE_INSTALL_PREFIX="$HOME/.local" \
    -DCMAKE_INSTALL_DATADIR="${XDG_DATA_HOME:-$HOME/.local/share}" \
    -DCMAKE_INSTALL_LIBDIR=lib \
    -DCMAKE_BUILD_RPATH="$HOME/.local/lib/wasmtime"
  cmake --build "$src/build" --target hyprimate
  cmake --install "$src/build"
  [[ -f "$HYPRIMATE_SO" ]] || die "Hyprimate build finished but $HYPRIMATE_SO is missing"
}

script_dir() {
  local src="${BASH_SOURCE[0]:-}"
  if [[ -n "$src" && -f "$src" ]]; then (cd "$(dirname "$src")" && pwd); fi
}

install_prism() {
  log "Installing hyprimate-prism shaders to $PRISM_DIR"
  local from="" d
  d="$(script_dir || true)"
  if [[ -n "$d" && -f "$d/effect.json" ]]; then
    from="$d"
  else
    from="$CACHE_DIR/repo"
    if (( DRY_RUN )); then
      info "[dry-run] would clone/pull $PRISM_REPO into $from"
    elif [[ -d "$from/.git" ]]; then
      git -C "$from" pull --quiet --ff-only || warn "could not update $from; using cached copy"
    else
      rm -rf "$from"; mkdir -p "$CACHE_DIR"
      git clone --quiet "$PRISM_REPO" "$from"
    fi
  fi
  if (( DRY_RUN )); then info "[dry-run] would copy effect.json inside-out.json prism.vert prism.frag from ${from}"; return 0; fi
  local f
  for f in effect.json inside-out.json prism.vert prism.frag; do
    [[ -f "$from/$f" ]] || die "missing $f in $from"
  done
  mkdir -p "$PRISM_DIR"
  for f in effect.json inside-out.json prism.vert prism.frag; do
    if [[ "$(readlink -f "$from/$f")" != "$(readlink -f "$PRISM_DIR/$f" 2>/dev/null || true)" ]]; then
      cp -f "$from/$f" "$PRISM_DIR/$f"
    fi
  done
  info "prism source: $from"
}

build_hyprexpo() {
  if (( NO_EXPO )); then info "hyprexpo: skipped (--no-expo)"; return 0; fi
  if [[ "$ARCH" != "x86_64" ]]; then
    info "hyprexpo: skipped on $ARCH. Hyprland 0.57.x supports the function hooks hyprexpo needs on x86-64 only, so it cannot load on this machine."
    [[ -f "$HYPREXPO_SO" ]] && EXPO_INSTALLED=1
    return 0
  fi
  if [[ -f "$HYPREXPO_SO" ]] && (( ! REBUILD )); then
    log "hyprexpo already installed at $HYPREXPO_SO"
    EXPO_INSTALLED=1
    return 0
  fi
  log "Building hyprexpo ($HYPREXPO_REF)"
  if (( DRY_RUN )); then info "[dry-run] would build hyprexpo and install $HYPREXPO_SO"; EXPO_INSTALLED=1; return 0; fi
  local src="$CACHE_DIR/hyprexpo"
  if ! ( sync_repo "$HYPREXPO_REPO" "$src" "$HYPREXPO_REF" && make -C "$src" all ); then
    warn "hyprexpo build failed; continuing without the workspace overview"
    return 0
  fi
  if [[ ! -f "$src/hyprexpo.so" ]]; then
    warn "hyprexpo build produced no hyprexpo.so; continuing without it"
    return 0
  fi
  mkdir -p "$LIB_DIR"
  install -m 0755 "$src/hyprexpo.so" "$HYPREXPO_SO"
  EXPO_INSTALLED=1
}

install_customizer() {
  if (( NO_CUSTOMIZER )); then info "Omarchy Customizer: skipped (--no-customizer)"; return 0; fi
  if ! have omarchy; then info "Omarchy Customizer: 'omarchy' CLI not found; skipping"; return 0; fi
  if [[ -f "$OMARCHY_CFG/plugins/$CUSTOMIZER_ID/manifest.json" ]]; then
    log "Omarchy Customizer already installed"
    return 0
  fi
  log "Installing Omarchy Customizer"
  if (( DRY_RUN )); then info "[dry-run] would run: omarchy plugin add $CUSTOMIZER_REPO --enable --yes"; return 0; fi
  local out rc=0
  out="$(omarchy plugin add "$CUSTOMIZER_REPO" --enable --yes 2>&1)" || rc=$?
  if (( rc != 0 )); then
    if grep -qi "already" <<< "$out"; then
      info "Omarchy Customizer already installed"
    else
      warn "omarchy plugin add failed (continuing): $out"
    fi
  else
    printf '%s\n' "$out" | sed 's/^/    /'
  fi
}

customizer_present() {
  (( NO_CUSTOMIZER )) && return 1
  [[ -f "$OMARCHY_CFG/plugins/$CUSTOMIZER_ID/manifest.json" ]] && return 0
  (( DRY_RUN )) && have omarchy && return 0
  return 1
}

# Is CUSTOMIZER_KEY bound outside our managed block?
key_bound_elsewhere() {
  local f="$BINDINGS" tmp rc=1
  [[ -f "$f" ]] || return 1
  tmp="$(mktemp)"
  pyblock strip "$f" > "$tmp"
  # ignore commented-out lines
  if grep -v '^[[:space:]]*--' "$tmp" | grep -Eq "(o\.(re)?bind|hl\.bind)[[:space:]]*\([[:space:]]*[\"'][^\"']*ALT[^\"']*SHIFT[^\"']*\+[[:space:]]*C[\"']"; then rc=0; fi
  if (( rc != 0 )) && grep -v '^[[:space:]]*--' "$tmp" | grep -Eq "(o\.(re)?bind|hl\.bind)[[:space:]]*\([[:space:]]*[\"'][^\"']*SHIFT[^\"']*ALT[^\"']*\+[[:space:]]*C[\"']"; then rc=0; fi
  rm -f "$tmp"
  return $rc
}

looknfeel_block() {
  cat <<EOF
-- Compiz-style look: rounded, frosted, soft shadows; Hyprimate cloth wobble,
-- paper-crumple open/close, and the hyprimate-prism workspace transition.
-- Managed by hyprimate-prism install.sh; remove with: install.sh --uninstall
hl.config({
  decoration = {
    rounding = 10,
    active_opacity = 0.96,
    inactive_opacity = 0.90,
    wobble = { enabled = false },
    blur = { enabled = true, size = 6 },
    shadow = { enabled = true, range = 18, offset = { 0, 4 } },
  },
})

hl.config({
  plugin = {
    hyprimate = {
      window = {
        style = "cloth",
        movement = { options = { cloth = { strength = 0.8, flutter = 0.6 } } },
        open = { effect = "bundled:paper-crumple", effect_duration = 450 },
        close = { effect = "bundled:paper-crumple", effect_duration = 400 },
      },
      workspace = {
        enabled = true,
        style = "cube",
        effect = "$PRISM_CFG/$EFFECT_FILE",
        effect_duration = 650,
        effect_parameters = '{"sides":$SIDES,"variant":$VARIANT,"tiltDegrees":$TILT,"zoom":$ZOOM}',
      },
    },
  },
})
EOF
}

autostart_block() {
  cat <<EOF
-- Load the Compiz-style plugins at login (hl.plugin.load() is a no-op on 0.57.2).
-- Managed by hyprimate-prism install.sh; remove with: install.sh --uninstall
hl.on("hyprland.start", function()
  local home = os.getenv("HOME")
  hl.exec_cmd("hyprctl plugin load " .. home .. "/.local/lib/hyprimate.so")
EOF
  if (( EXPO_INSTALLED )) && [[ "$ARCH" == "x86_64" ]]; then
    printf '%s\n' '  hl.exec_cmd("hyprctl plugin load " .. home .. "/.local/lib/hyprexpo.so")'
  fi
  printf '%s\n' 'end)'
}

bindings_block() {
  cat <<EOF
-- Omarchy Customizer overlay. Managed by hyprimate-prism install.sh.
o.bind("$CUSTOMIZER_KEY", "Omarchy Customizer", "omarchy-shell shell toggle $CUSTOMIZER_ID")
EOF
}

check_lua() {
  local f="$1" tool=""
  for tool in luac5.4 luac luac5.5; do have "$tool" && break; tool=""; done
  [[ -n "$tool" ]] || return 0
  "$tool" -p "$f"
}

configure() {
  log "Writing managed config blocks in $HYPR_DIR"
  if (( DRY_RUN )); then
    info "[dry-run] would update $LOOKNFEEL:"
    looknfeel_block | sed 's/^/      /'
    info "[dry-run] would update $AUTOSTART:"
    autostart_block | sed 's/^/      /'
    if customizer_present && ! key_bound_elsewhere; then
      info "[dry-run] would add to $BINDINGS:"; bindings_block | sed 's/^/      /'
    fi
    return 0
  fi
  mkdir -p "$HYPR_DIR"
  looknfeel_block | set_block "$LOOKNFEEL"
  autostart_block | set_block "$AUTOSTART"
  if customizer_present; then
    if key_bound_elsewhere; then
      info "$CUSTOMIZER_KEY is already bound in $BINDINGS; leaving bindings alone"
      remove_block "$BINDINGS"
    else
      bindings_block | set_block "$BINDINGS"
    fi
  elif (( NO_CUSTOMIZER )) || ! have omarchy; then
    : # leave any existing binding block as is
  fi
  local f
  for f in "$LOOKNFEEL" "$AUTOSTART" "$BINDINGS"; do
    [[ -f "$f" ]] || continue
    check_lua "$f" || die "generated $f fails a Lua syntax check"
  done
}

activate() {
  if ! live_session; then
    log "Not in a live Hyprland session; plugins load at next login"
    return 0
  fi
  log "Loading plugins and reloading Hyprland"
  if [[ -f "$HYPRIMATE_SO" ]] && ! plugin_loaded "hyprimate"; then
    hyprctl plugin load "$HYPRIMATE_SO" >/dev/null || warn "hyprctl plugin load hyprimate failed"
  fi
  if (( EXPO_INSTALLED )) && [[ "$ARCH" == "x86_64" && -f "$HYPREXPO_SO" ]] && ! plugin_loaded "hyprexpo"; then
    hyprctl plugin load "$HYPREXPO_SO" >/dev/null || warn "hyprctl plugin load hyprexpo failed; continuing without it"
  fi
  hyprctl reload >/dev/null || warn "hyprctl reload failed"
  local errs
  errs="$(hyprctl configerrors 2>&1 || true)"
  if [[ -n "${errs//[[:space:]]/}" ]]; then
    printf 'ERROR: Hyprland reported config errors after the change:\n%s\n' "$errs" >&2
    printf 'Rolling back %s from %s\n' "$HYPR_DIR" "$BACKUP" >&2
    restore_hypr || true
    hyprctl reload >/dev/null || true
    exit 1
  fi
  info "hyprctl configerrors: clean"
}

# ---------------------------------------------------------------- main

main() {
  [[ -n "${HOME:-}" ]] || die "HOME is not set"
  have python3 || die "python3 is required (used to edit the managed config blocks)"
  if (( UNINSTALL )); then do_uninstall; return 0; fi

  log "hyprimate-prism Compiz setup on $ARCH$( (( DRY_RUN )) && printf ' (dry run)')"
  info "prism: sides=$SIDES variant=$VARIANT tilt=$TILT zoom=$ZOOM effect=$EFFECT_FILE"
  if [[ ! -d "$HYPR_DIR" ]]; then
    warn "$HYPR_DIR does not exist; this does not look like an Omarchy/Hyprland Lua config. It will be created."
  fi

  install_deps
  make_backup
  build_hyprimate
  install_prism
  build_hyprexpo
  install_customizer
  configure
  if (( DRY_RUN )); then log "Dry run complete; nothing was changed"; return 0; fi
  activate

  log "Done."
  info "Workspace switch: ${SIDES}-sided prism ($EFFECT_FILE). Change with --sides N / --inside-out and re-run."
  if customizer_present || [[ -f "$OMARCHY_CFG/plugins/$CUSTOMIZER_ID/manifest.json" ]]; then
    info "Omarchy Customizer: $CUSTOMIZER_KEY"
  fi
  info "Backup: $BACKUP/"
  info "Undo: $0 --uninstall   (or restore files from the backup)"
  if (( ${#WARNINGS[@]} )); then
    printf 'Finished with %d warning(s):\n' "${#WARNINGS[@]}"
    printf '  - %s\n' "${WARNINGS[@]}"
  fi
}

main
