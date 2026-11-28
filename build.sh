#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

ROOT_DIR=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
OUT_DIR=${PROF_OUT_DIR:-"$ROOT_DIR/out"}
BUILD_DIR=${PROF_BUILD_DIR:-"$ROOT_DIR/.build"}
CHROOT_DIR="$BUILD_DIR/rootfs"
ISO_ROOT="$BUILD_DIR/iso-root"
ARCH=amd64
MIRROR=${PROF_UBUNTU_MIRROR:-http://archive.ubuntu.com/ubuntu}
MIN_FREE_BYTES=$((15 * 1024 * 1024 * 1024))
BASE_CODENAME=noble
RESUME=${PROF_RESUME:-0}
SKIP_CHROOT=${PROF_SKIP_CHROOT:-0}
SQUASH_LEVEL=${PROF_SQUASH_LEVEL:-10}
MOUNTED=()

log() { printf '[build] %s\n' "$*"; }
die() { printf '[build] ERROR: %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }
root() { if [[ $(id -u) -eq 0 ]]; then command "$@"; else sudo "$@"; fi; }
unmount_recorded_mounts() {
  local index
  for ((index=${#MOUNTED[@]}-1; index>=0; index--)); do
    root umount -R "${MOUNTED[index]}" >/dev/null 2>&1 || root umount "${MOUNTED[index]}" >/dev/null 2>&1 || return 1
  done
  MOUNTED=()
}
unmount_stale_chroot_mounts() {
  local point target
  for point in sys proc run dev/pts dev; do
    target="$CHROOT_DIR/$point"
    if root mountpoint -q "$target"; then
      root umount -R "$target" >/dev/null 2>&1 || root umount "$target" >/dev/null 2>&1 || die "failed to clear stale chroot mount: $point"
    fi
    if root mountpoint -q "$target"; then die "stale chroot mount remains at $point"; fi
  done
}
[[ "$RESUME" == 0 || "$RESUME" == 1 ]] || die 'PROF_RESUME must be 0 or 1'
[[ "$SKIP_CHROOT" == 0 || "$SKIP_CHROOT" == 1 ]] || die 'PROF_SKIP_CHROOT must be 0 or 1'
[[ "$SKIP_CHROOT" == 0 || "$RESUME" == 1 ]] || die 'PROF_SKIP_CHROOT=1 requires PROF_RESUME=1'
[[ "$SQUASH_LEVEL" =~ ^([1-9]|1[0-9]|2[0-2])$ ]] || die 'PROF_SQUASH_LEVEL must be an integer from 1 to 22'
cleanup() {
  set +e
  unmount_recorded_mounts || true
}
trap cleanup EXIT INT TERM

[[ $(id -u) -eq 0 ]] || die 'run this builder with sudo so privileged file creation and redirections are safe'
[[ "$BUILD_DIR" != / && "$BUILD_DIR" != "$ROOT_DIR" && "$BUILD_DIR" != "$OUT_DIR" ]] || die 'unsafe build directory'
[[ "$BUILD_DIR" != *$'\n'* && "$OUT_DIR" != *$'\n'* ]] || die 'paths must not contain newlines'

available=$(df -PB1 "$ROOT_DIR" | awk 'NR==2 {print $4}')
[[ "$available" =~ ^[0-9]+$ ]] || die 'could not determine available disk space'
if ((available < MIN_FREE_BYTES)); then
  die "at least 15 GiB of free disk space is recommended (currently $((available / 1024 / 1024 / 1024)) GiB)"
fi

required=(debootstrap mksquashfs xorriso grub-mkrescue grub-file mcopy mkfs.vfat python3)
missing=()
for tool in "${required[@]}"; do have "$tool" || missing+=("$tool"); done
if ((${#missing[@]})); then
  die "missing build tools: ${missing[*]}; install debootstrap squashfs-tools xorriso grub-pc-bin grub-efi-amd64-bin mtools dosfstools python3-pil"
fi
python3 -c 'from PIL import Image' >/dev/null 2>&1 || die 'python3-pil is required to generate assets'

log 'generating reproducible visual assets'
python3 "$ROOT_DIR/assets/generate-assets.py"
if [[ -n ${SUDO_USER:-} && ${SUDO_USER} != root ]]; then
  chown -R "$SUDO_USER:$(id -gn "$SUDO_USER")" "$ROOT_DIR/assets/generated"
fi

log 'generating PROF design system (color scheme, Kvantum colors, ProfOS icon theme)'
python3 "$ROOT_DIR/design/build-design-system.py"
if [[ -n ${SUDO_USER:-} && ${SUDO_USER} != root ]]; then
  chown -R "$SUDO_USER:$(id -gn "$SUDO_USER")" "$ROOT_DIR/config/icons" "$ROOT_DIR/config/plasma" "$ROOT_DIR/config/skel" "$ROOT_DIR/docs"
fi

# Prefer resolute only when both the local debootstrap script and official mirror release exist.
if [[ -f /usr/share/debootstrap/scripts/resolute ]] && \
   curl --proto '=http,https' --connect-timeout 8 --max-time 20 -fsS "$MIRROR/dists/resolute/Release" -o /dev/null; then
  BASE_CODENAME=resolute
else
  BASE_CODENAME=noble
  log 'resolute debootstrap script or mirror metadata unavailable; falling back to noble (24.04 LTS)'
fi
log "selected Ubuntu base: ${BASE_CODENAME}"

mkdir -p "$OUT_DIR" "$BUILD_DIR"
if [[ "$RESUME" == 1 ]]; then
  [[ -d "$CHROOT_DIR/etc/apt" && -x "$CHROOT_DIR/root/chroot-setup.sh" ]] || die 'resume requested but no retained chroot setup is available'
  root_base=$(sed -n 's/^VERSION_CODENAME=//p' "$CHROOT_DIR/etc/os-release" | tr -d '"')
  [[ "$root_base" == "$BASE_CODENAME" ]] || die "retained chroot base ${root_base:-unknown} does not match selected ${BASE_CODENAME}"
  unmount_stale_chroot_mounts
  log 'resuming retained root filesystem and preserving downloaded APT packages'
  root rm -rf -- "$ISO_ROOT"
else
  # Remove only the two owned build products; never recursively clear the user-supplied parent.
  [[ ! -d "$CHROOT_DIR" ]] || unmount_stale_chroot_mounts
  root rm -rf -- "$CHROOT_DIR" "$ISO_ROOT"
fi
mkdir -p "$CHROOT_DIR" "$ISO_ROOT/casper" "$ISO_ROOT/boot/grub"

log 'bootstrapping Ubuntu minimal root filesystem'
if [[ "$RESUME" == 1 ]]; then
  log 'skipping debootstrap because PROF_RESUME=1'
else
  root debootstrap --arch="$ARCH" --variant=minbase --components=main,restricted,universe,multiverse \
    --include=ca-certificates,curl,gnupg,gpg-agent,ubuntu-keyring,systemd,initramfs-tools \
    "$BASE_CODENAME" "$CHROOT_DIR" "$MIRROR"
fi

# Copy all project-controlled configuration and executable files into the new root.
root install -d "$CHROOT_DIR/root" "$CHROOT_DIR/etc/skel" "$CHROOT_DIR/usr/local/bin" \
  "$CHROOT_DIR/usr/local/sbin" "$CHROOT_DIR/etc/apt/preferences.d" \
  "$CHROOT_DIR/etc/udev/rules.d" "$CHROOT_DIR/etc/firefox/policies" \
  "$CHROOT_DIR/etc/skel/.mozilla/firefox" \
  "$CHROOT_DIR/etc/calamares/modules" "$CHROOT_DIR/etc/calamares/branding/prof-os" \
  "$CHROOT_DIR/usr/share/backgrounds/prof-os" "$CHROOT_DIR/usr/share/icons/hicolor/512x512/apps" \
  "$CHROOT_DIR/root/prof-build-assets"
root cp -a "$ROOT_DIR/config/skel/." "$CHROOT_DIR/etc/skel/"
root rm -rf -- "$CHROOT_DIR/usr/share/icons/ProfOS"
root install -d "$CHROOT_DIR/usr/share/icons"
root cp -a "$ROOT_DIR/config/icons/ProfOS" "$CHROOT_DIR/usr/share/icons/ProfOS"
root rm -rf -- "$CHROOT_DIR/usr/share/plasma/desktoptheme/prof-glass"
root install -d "$CHROOT_DIR/usr/share/plasma/desktoptheme"
root cp -a "$ROOT_DIR/config/plasma/desktoptheme/prof-glass" "$CHROOT_DIR/usr/share/plasma/desktoptheme/prof-glass"
# Window decoration and Windows 11-style Fluent icon theme.
root rm -rf -- "$CHROOT_DIR/usr/share/aurorae/themes/ProfFluent-dark"
root install -d "$CHROOT_DIR/usr/share/aurorae/themes"
root cp -a "$ROOT_DIR/config/aurorae/ProfFluent-dark" "$CHROOT_DIR/usr/share/aurorae/themes/ProfFluent-dark"
bash "$ROOT_DIR/scripts/install-fluent-icons.sh" "$CHROOT_DIR"
# Stale Plasma SVG caches would keep showing the previous panel theme on resumed builds.
root rm -rf -- "$CHROOT_DIR/home/prof/.cache/plasma-svgelements"* "$CHROOT_DIR/home/prof/.cache/plasma_theme_"* \
  "$CHROOT_DIR/home/prof/.cache/icon-cache.kcache" 2>/dev/null || true
root install -m 0644 "$ROOT_DIR/config/apt/nosnap.pref" "$CHROOT_DIR/etc/apt/preferences.d/nosnap.pref"
root install -m 0644 "$ROOT_DIR/config/udev/99-prof-hardware.rules" "$CHROOT_DIR/etc/udev/rules.d/99-prof-hardware.rules"
root install -m 0644 "$ROOT_DIR/config/firefox/policies.json" "$CHROOT_DIR/etc/firefox/policies/policies.json"
root install -m 0644 "$ROOT_DIR/config/firefox/profiles.ini" "$CHROOT_DIR/etc/skel/.mozilla/firefox/profiles.ini"
if [[ -d "$ROOT_DIR/config/firefox/profiles" ]]; then
  root cp -a "$ROOT_DIR/config/firefox/profiles" "$CHROOT_DIR/etc/skel/.mozilla/firefox/"
fi
root cp -a "$ROOT_DIR/config/calamares/." "$CHROOT_DIR/etc/calamares/"
# Calamares loads its installed shellprocess plugin by the canonical module name.
if [[ -f "$ROOT_DIR/config/calamares/modules/shellprocess-prof.conf" ]]; then
  root install -m 0644 "$ROOT_DIR/config/calamares/modules/shellprocess-prof.conf" "$CHROOT_DIR/etc/calamares/modules/shellprocess.conf"
fi
root install -m 0755 "$ROOT_DIR/scripts/prof-mode" "$CHROOT_DIR/usr/local/bin/prof-mode"
root install -m 0755 "$ROOT_DIR/scripts/prof-subsystem" "$CHROOT_DIR/usr/local/bin/prof-subsystem"
root install -m 0755 "$ROOT_DIR/scripts/prof-hub" "$CHROOT_DIR/usr/local/bin/prof-hub"
root install -m 0755 "$ROOT_DIR/scripts/prof-post-install" "$CHROOT_DIR/usr/local/sbin/prof-post-install"
root install -m 0755 "$ROOT_DIR/scripts/chroot-setup.sh" "$CHROOT_DIR/root/chroot-setup.sh"
root cp -a "$ROOT_DIR/assets/generated/." "$CHROOT_DIR/root/prof-build-assets/"
root cp -a "$ROOT_DIR/assets/generated/wallpaper-dark.png" "$CHROOT_DIR/usr/share/backgrounds/prof-os/wallpaper-dark.png"
root cp -a "$ROOT_DIR/assets/generated/wallpaper-waves.png" "$CHROOT_DIR/usr/share/backgrounds/prof-os/wallpaper-waves.png"
# Inter is the PROF OS UI typeface (closest open match to the Windows 11 Segoe look).
root install -d "$CHROOT_DIR/usr/share/fonts/truetype/inter"
root install -m 0644 "$ROOT_DIR"/assets/fonts/Inter/*.ttf "$CHROOT_DIR/usr/share/fonts/truetype/inter/"
root chroot "$CHROOT_DIR" fc-cache -f /usr/share/fonts/truetype/inter >/dev/null 2>&1 || true
# Windows 11-style Start menu applet used by the centered taskbar.
root rm -rf -- "$CHROOT_DIR/usr/share/plasma/plasmoids/org.profos.start"
root install -d "$CHROOT_DIR/usr/share/plasma/plasmoids"
root cp -a "$ROOT_DIR/config/plasma/plasmoids/org.profos.start" "$CHROOT_DIR/usr/share/plasma/plasmoids/org.profos.start"
root cp -a "$ROOT_DIR/assets/generated/logo.png" "$CHROOT_DIR/usr/share/icons/hicolor/512x512/apps/prof-os.png"
root cp -a "$ROOT_DIR/assets/generated/banner.png" "$CHROOT_DIR/etc/calamares/branding/prof-os/banner.png"
root cp -a "$ROOT_DIR/assets/generated/logo.png" "$CHROOT_DIR/etc/calamares/branding/prof-os/logo.png"

# A minimal chroot DNS configuration is copied rather than bind-mounting the host resolver.
if [[ -e /etc/resolv.conf ]]; then
  root rm -f -- "$CHROOT_DIR/etc/resolv.conf"
  root cp -L /etc/resolv.conf "$CHROOT_DIR/etc/resolv.conf"
fi

mount_bind() {
  local source=$1 target=$2
  root mount --rbind "$source" "$target"
  MOUNTED+=("$target")
  root mount --make-rslave "$target"
}
for point in dev dev/pts run proc sys; do root mkdir -p "$CHROOT_DIR/$point"; done
mount_bind /dev "$CHROOT_DIR/dev"
mount_bind /dev/pts "$CHROOT_DIR/dev/pts"
mount_bind /run "$CHROOT_DIR/run"
mount_bind /proc "$CHROOT_DIR/proc"
mount_bind /sys "$CHROOT_DIR/sys"

if [[ "$SKIP_CHROOT" == 1 ]]; then
  [[ -s "$BUILD_DIR/filesystem.manifest" && -s "$BUILD_DIR/filesystem.size" ]] || die 'skip-chroot requested but completed filesystem metadata is missing'
  for package in calamares code fastfetch firefox zstd; do
    package_status=$(root chroot "$CHROOT_DIR" dpkg-query -W -f='${Status}' "$package" 2>/dev/null) || die "skip-chroot validation could not query ${package}"
    [[ "$package_status" == 'install ok installed' ]] || die "skip-chroot validation found ${package} is not installed"
  done
  [[ -x "$CHROOT_DIR/usr/local/bin/ollama" ]] || die 'skip-chroot validation found Ollama is not installed'
  log 'skipping target customization after validating the retained chroot'
else
  log 'installing desktop, browsers, container tools, fonts, and live user'
  root env PROF_BASE_CODENAME="$BASE_CODENAME" PROF_UBUNTU_MIRROR="$MIRROR" \
    chroot "$CHROOT_DIR" /bin/bash /root/chroot-setup.sh
fi

# The retained live account may predate newer skeleton settings; keep its Plasma panel
# floating preferences in the correct plasmashellrc file on resumed builds.
if [[ -d "$CHROOT_DIR/home/prof" ]]; then
  for rel in .config/plasmarc .config/plasmashellrc .config/kdeglobals .config/kwinrc \
    .config/Kvantum/kvantum.kvconfig .config/Kvantum/ProfFluentDark/ProfFluentDark.kvconfig \
    .config/Kvantum/ProfFluentDark/ProfFluentDark.svg .local/share/color-schemes/ProfGlassDark.colors \
    .bashrc .config/konsolerc .local/share/konsole/Ubuntu.profile .local/share/konsole/Ubuntu.colorscheme; do
    root install -D -m 0644 "$ROOT_DIR/config/skel/$rel" "$CHROOT_DIR/home/prof/$rel"
    root chown --reference="$CHROOT_DIR/home/prof/.config" "$CHROOT_DIR/home/prof/$rel"
  done
  root chroot "$CHROOT_DIR" usermod --shell /bin/bash prof
  root chown -R --reference="$CHROOT_DIR/home/prof/.config" "$CHROOT_DIR/home/prof/.local/share/konsole"
  # A stale applet layout would keep the previous dock instead of the new default taskbar.
  root rm -f -- "$CHROOT_DIR/home/prof/.config/plasma-org.kde.plasma.desktop-appletsrc"
  root chown -R --reference="$CHROOT_DIR/home/prof/.config" \
    "$CHROOT_DIR/home/prof/.config/Kvantum" "$CHROOT_DIR/home/prof/.local/share/color-schemes" 2>/dev/null || true
fi

# Resumed builds keep an older SDDM autologin; force the X11 session that has a window manager.
root install -d "$CHROOT_DIR/etc/sddm.conf.d"
printf '[Autologin]\nUser=prof\nSession=plasma.desktop\nRelogin=false\n' | root tee "$CHROOT_DIR/etc/sddm.conf.d/10-prof-live.conf" >/dev/null
log 'installing PROF OS Windows 11-style centered taskbar layout'
root install -D -m 0644 \
  "$ROOT_DIR/config/plasma/layout-templates/org.kde.plasma.desktop.defaultPanel/contents/layout.js" \
  "$CHROOT_DIR/usr/share/plasma/layout-templates/org.kde.plasma.desktop.defaultPanel/contents/layout.js"
log 'applying PROF OS floating insets to Plasma panel views'
python3 "$ROOT_DIR/scripts/apply-plasma-panel-insets.py" "$CHROOT_DIR"

# Build downloads and package indexes are not needed in the live system.
log 'removing APT archives, package indexes, and temporary files from the live system'
root chroot "$CHROOT_DIR" apt-get clean
for path in /var/lib/apt/lists /tmp /var/tmp; do
  root find "$CHROOT_DIR$path" -mindepth 1 -maxdepth 1 -exec rm -rf -- '{}' +
done

# Refresh initramfs and record the live package manifest before omitting /boot from squashfs.
root chroot "$CHROOT_DIR" update-initramfs -u -k all
root mkdir -p "$ISO_ROOT/casper"
root chroot "$CHROOT_DIR" dpkg-query -W '-f=${Package}\t${Version}\n' | sort >"$BUILD_DIR/filesystem.manifest"
root install -m 0644 "$BUILD_DIR/filesystem.manifest" "$ISO_ROOT/casper/filesystem.manifest"

kernel=$(find "$CHROOT_DIR/boot" -maxdepth 1 -type f -name 'vmlinuz-*' -printf '%f\n' | sort -V | tail -n1)
[[ -n "$kernel" ]] || die 'no installed Linux kernel was found'
version=${kernel#vmlinuz-}
initrd="$CHROOT_DIR/boot/initrd.img-$version"
[[ -s "$initrd" ]] || die "matching initrd is missing for $kernel"
root install -m 0644 "$CHROOT_DIR/boot/$kernel" "$ISO_ROOT/casper/vmlinuz"
root install -m 0644 "$initrd" "$ISO_ROOT/casper/initrd"
root du -sx --block-size=1 "$CHROOT_DIR" | awk '{print $1}' >"$BUILD_DIR/filesystem.size"
root install -m 0644 "$BUILD_DIR/filesystem.size" "$ISO_ROOT/casper/filesystem.size"

log 'unmounting chroot pseudo-filesystems before compression'
unmount_recorded_mounts || die 'failed to unmount a chroot bind mount before SquashFS creation'
for point in dev/pts dev run proc sys; do
  if root mountpoint -q "$CHROOT_DIR/$point"; then die "chroot mount remains active at $point"; fi
done

log 'compressing root filesystem with zstd'
root mksquashfs "$CHROOT_DIR" "$ISO_ROOT/casper/filesystem.squashfs" \
  -comp zstd -Xcompression-level "$SQUASH_LEVEL" -noappend -xattrs -e boot
squash_bytes=$(stat -c %s "$ISO_ROOT/casper/filesystem.squashfs")
((squash_bytes <= 4294967295)) || die "filesystem.squashfs is ${squash_bytes} bytes and exceeds the ISO file-size limit; raise compression level or reduce the installed rootfs"

cat >"$BUILD_DIR/grub.cfg" <<'EOF'
set default=0
set timeout=8
if serial --unit=0 --speed=115200; then
  terminal_input console serial
  terminal_output console serial
fi
menuentry "Start PROF OS v2 (Live)" {
  search --no-floppy --label --set=root PROF_OS_V2
  linux /casper/vmlinuz boot=casper username=prof hostname=prof-os quiet splash console=tty0 console=ttyS0,115200n8 ---
  initrd /casper/initrd
}
menuentry "Start PROF OS v2 (Live, safe graphics)" {
  search --no-floppy --label --set=root PROF_OS_V2
  linux /casper/vmlinuz boot=casper username=prof hostname=prof-os nomodeset console=tty0 console=ttyS0,115200n8 ---
  initrd /casper/initrd
}
EOF
root install -m 0644 "$BUILD_DIR/grub.cfg" "$ISO_ROOT/boot/grub/grub.cfg"

log 'creating hybrid BIOS/UEFI ISO'
iso="$OUT_DIR/prof-os-v2-amd64.iso"
root grub-mkrescue -o "$iso" -volid PROF_OS_V2 "$ISO_ROOT"
root chmod 0644 "$iso"
(cd "$OUT_DIR" && root sha256sum "$(basename -- "$iso")" >"$(basename -- "$iso").sha256")

# The manifest records the release actually selected, useful when resolving Noble fallback.
ISO_SHA=$(awk '{print $1}' "$iso.sha256")
BUILD_TIME=$(date -u +'%Y-%m-%dT%H:%M:%SZ')
python3 - "$OUT_DIR/BUILD_MANIFEST.json" "$BASE_CODENAME" "$ARCH" "$ISO_SHA" "$BUILD_TIME" "$kernel" <<'PY'
import json, pathlib, sys
path, base, arch, sha256, built_at, kernel = sys.argv[1:]
manifest = {
    "product": "PROF OS",
    "version": "2.0",
    "base_codename": base,
    "architecture": arch,
    "kernel": kernel,
    "iso": "prof-os-v2-amd64.iso",
    "sha256": sha256,
    "built_at_utc": built_at,
}
pathlib.Path(path).write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
PY
log "ISO built: $iso"
log "SHA-256: $ISO_SHA"
log "base recorded in $OUT_DIR/BUILD_MANIFEST.json"
