#!/usr/bin/env bash
# Install the Fluent (Windows 11-style) dark icon theme into a target root as "ProfFluent".
# Source: vinceliuice/Fluent-icon-theme (GPL-3.0), pinned for reproducible builds.
# Usage: install-fluent-icons.sh /path/to/rootfs
set -euo pipefail
ROOT=${1:?target rootfs}
PIN=c8a244f571ef8fb47812bdc9dbce76546cedce69
CACHE=${PROF_CACHE_DIR:-/home/ubuntu/.cache/prof-os}/fluent-icon-theme
if [[ ! -d "$CACHE/.git" ]]; then
  mkdir -p "$(dirname "$CACHE")"
  git clone -q https://github.com/vinceliuice/Fluent-icon-theme.git "$CACHE"
fi
git -C "$CACHE" fetch -q --depth 1 origin "$PIN" 2>/dev/null || true
git -C "$CACHE" checkout -q "$PIN"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
(cd "$CACHE" && ./install.sh -d "$TMP" standard >/dev/null)
DEST="$ROOT/usr/share/icons/ProfFluent"
sudo rm -rf "$DEST"
sudo install -d "$ROOT/usr/share/icons"
sudo cp -a "$TMP/Fluent-dark" "$DEST"
# Brand icons from the PROF design system fill any gap; Breeze Dark covers the rest.
sudo sed -i -e 's/^Name=.*/Name=ProfFluent/' -e 's/^Inherits=.*/Inherits=breeze-dark,ProfOS,hicolor/' "$DEST/index.theme"
sudo cp "$CACHE/COPYING" "$DEST/COPYING"
sudo rm -f "$DEST/icon-theme.cache"
echo "installed ProfFluent icons into $DEST"
