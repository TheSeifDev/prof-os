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
# Fluent-dark uses relative links to hidden sibling base directories; install both bases too.
ICON_ROOT="$ROOT/usr/share/icons"
DEST="$ICON_ROOT/ProfFluent"
sudo rm -rf "$DEST" "$ICON_ROOT/.Fluent-base" "$ICON_ROOT/.Fluent-dark-base"
sudo install -d "$ICON_ROOT"
sudo cp -a "$TMP/.Fluent-base" "$ICON_ROOT/.Fluent-base"
sudo cp -a "$TMP/.Fluent-dark-base" "$ICON_ROOT/.Fluent-dark-base"
sudo cp -a "$TMP/Fluent-dark" "$DEST"
# Brand icons from the PROF design system fill any gap; Breeze Dark covers the rest.
sudo sed -i -e 's/^Name=.*/Name=ProfFluent/' -e 's/^Inherits=.*/Inherits=breeze-dark,ProfOS,hicolor/' "$DEST/index.theme"
# Fluent ships old native icons for these apps, which shadow the PROF theme inherited below.
# Use full-size colored glyphs so neither icon falls back to the old grey desktop artwork.
REPO_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
PROF_APPS="$REPO_DIR/config/icons/taskbar"
for name in utilities-terminal terminal konsole org.kde.konsole \
            preferences-system systemsettings org.kde.systemsettings; do
  case "$name" in
    preferences-system|systemsettings|org.kde.systemsettings) artwork=settings ;;
    *) artwork=terminal ;;
  esac
  # Fluent's scalable@2x and scalable@3x directories link to this same base tree.
  sudo install -m 0644 "$PROF_APPS/$artwork.svg" "$DEST/scalable/apps/$name.svg"
done
sudo cp "$CACHE/COPYING" "$DEST/COPYING"
sudo rm -f "$DEST/icon-theme.cache"
echo "installed ProfFluent icons into $DEST"
