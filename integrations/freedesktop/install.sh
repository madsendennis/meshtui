#!/bin/sh
# meshtui freedesktop integration: makes MeshTUI the default handler for mesh
# files (STL/PLY/OBJ/DRC/GLB) so double-clicking them in a graphical file
# manager opens them in MeshTUI inside a Kitty-graphics-capable terminal,
# and registers a thumbnailer so Nautilus shows rendered mesh previews.
#
#   ./install.sh                          # user install (recommended)
#   XDG_DATA_HOME=/usr/local/share sudo -E ./install.sh   # system-wide
#
# Set TERMINAL_CMD to change the launcher (default: xdg-terminal-exec, falling
# back to kitty). Examples: TERMINAL_CMD=ghostty, TERMINAL_CMD=wezterm
#
# Thumbnail note: gnome-desktop runs thumbnailers in a bubblewrap sandbox that
# only mounts /usr, so Nautilus previews need a meshtui binary under /usr
# (e.g. sudo install -Dm755 meshtui /usr/bin/meshtui). The thumbnailer is
# still registered for other file managers; the installer warns if no
# /usr/bin/meshtui exists.
set -eu

DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"

if ! command -v meshtui >/dev/null 2>&1; then
    echo "install.sh: meshtui not found on PATH (install it first)" >&2
    exit 1
fi

if [ -z "${TERMINAL_CMD:-}" ]; then
    if command -v xdg-terminal-exec >/dev/null 2>&1; then
        TERMINAL_CMD=xdg-terminal-exec
    else
        TERMINAL_CMD=kitty
    fi
fi

MIME_DIR="$DATA_HOME/mime"
APP_DIR="$DATA_HOME/applications"
THUMB_DIR="$DATA_HOME/thumbnailers"
mkdir -p "$MIME_DIR/packages" "$APP_DIR" "$THUMB_DIR"

MESHTUI_BIN="$(command -v meshtui)"
# Prefer a /usr copy for thumbnails: gnome-desktop's bwrap sandbox mounts
# only /usr, so Nautilus cannot run a thumbnailer from ~/.local/bin.
THUMB_BIN="$MESHTUI_BIN"
if [ -x /usr/bin/meshtui ]; then
    THUMB_BIN=/usr/bin/meshtui
elif [ -x /usr/local/bin/meshtui ]; then
    # /usr/local is NOT in the sandbox either, but keep it for non-GNOME FMs.
    THUMB_BIN=/usr/local/bin/meshtui
fi

cat > "$MIME_DIR/packages/meshtui-mesh.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">
  <mime-type type="model/stl">
    <comment>STL 3D mesh</comment>
    <glob weight="100" pattern="*.stl"/>
  </mime-type>
  <mime-type type="model/ply">
    <comment>PLY 3D mesh</comment>
    <glob weight="100" pattern="*.ply"/>
  </mime-type>
  <mime-type type="model/obj">
    <comment>Wavefront OBJ 3D mesh</comment>
    <glob weight="100" pattern="*.obj"/>
  </mime-type>
  <mime-type type="model/x-draco">
    <comment>Draco compressed 3D mesh</comment>
    <glob weight="100" pattern="*.drc"/>
  </mime-type>
</mime-info>
EOF

cat > "$APP_DIR/meshtui.desktop" <<EOF
[Desktop Entry]
Name=MeshTUI
Comment=Terminal 3D mesh viewer (Kitty graphics protocol)
Exec=$TERMINAL_CMD meshtui %f
Type=Application
Terminal=false
Categories=Graphics;3DGraphics;Viewer;
MimeType=model/stl;model/ply;model/obj;model/x-draco;model/gltf-binary;model/gltf+json;
Keywords=mesh;3d;stl;ply;obj;glb;draco;
EOF

# Glob weight 100 makes the filename rule beat content sniffing, so ASCII
# meshes (which sniff as text/plain) still get the mesh type.
update-mime-database "$MIME_DIR"

if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$APP_DIR"
fi

for t in model/stl model/ply model/obj model/x-draco model/gltf-binary; do
    xdg-mime default meshtui.desktop "$t"
done

# Thumbnailer: file managers render mesh previews via --screenshot. The
# %sx%s expands to e.g. 256x256 (both %s get the requested size).
cat > "$THUMB_DIR/meshtui.thumbnailer" <<EOF
[Thumbnailer Entry]
TryExec=$THUMB_BIN
Exec=$THUMB_BIN %i --screenshot %o --size %sx%s
MimeType=model/stl;model/ply;model/obj;model/x-draco;model/gltf-binary;
EOF

echo "meshtui is now the default handler for STL/PLY/OBJ/DRC/GLB files"
echo "launcher: $TERMINAL_CMD meshtui %f"
echo "thumbnailer: $THUMB_BIN %i --screenshot %o --size %sx%s"
case "$THUMB_BIN" in
    /usr/bin/*) ;;
    *)
        echo "warning: $THUMB_BIN is outside /usr/bin — GNOME Files (Nautilus)" >&2
        echo "  runs thumbnailers in a sandbox that only mounts /usr, so mesh" >&2
        echo "  thumbnails will silently fail there. Fix with:" >&2
        echo "  sudo install -Dm755 $MESHTUI_BIN /usr/bin/meshtui" >&2
        echo "  then re-run this script." >&2
        ;;
esac
echo "restart your file manager to pick up the change"
