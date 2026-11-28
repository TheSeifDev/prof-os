#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

log() { printf '[chroot-setup] %s\n' "$*"; }
die() { printf '[chroot-setup] ERROR: %s\n' "$*" >&2; exit 1; }
[[ $(id -u) -eq 0 ]] || die 'must run as root inside the target chroot'

BASE_CODENAME=${PROF_BASE_CODENAME:-${VERSION_CODENAME:-noble}}
UBUNTU_MIRROR=${PROF_UBUNTU_MIRROR:-http://archive.ubuntu.com/ubuntu}
SECURITY_MIRROR=${PROF_SECURITY_MIRROR:-http://security.ubuntu.com/ubuntu}
export DEBIAN_FRONTEND=noninteractive

install -d -m 0755 /etc/apt/apt.conf.d
cat >/etc/apt/apt.conf.d/80prof-retries <<'EOF'
Acquire::Retries "5";
Acquire::http::Timeout "120";
Acquire::https::Timeout "120";
EOF

cat >/etc/apt/sources.list.d/prof-os.list <<EOF
# Managed by PROF OS build.sh; selected base: ${BASE_CODENAME}
deb ${UBUNTU_MIRROR} ${BASE_CODENAME} main restricted universe multiverse
deb ${UBUNTU_MIRROR} ${BASE_CODENAME}-updates main restricted universe multiverse
deb ${SECURITY_MIRROR} ${BASE_CODENAME}-security main restricted universe multiverse
EOF
rm -f /etc/apt/sources.list /etc/apt/sources.list.d/ubuntu.sources
apt-get update

has_candidate() {
  local candidate
  candidate=$(apt-cache policy "$1" 2>/dev/null | awk '/^[[:space:]]*Candidate:/ { value=$2 } END { print value }')
  [[ -n "$candidate" && "$candidate" != '(none)' ]]
}

install_required() {
  local package
  local -a available=()
  for package in "$@"; do
    if has_candidate "$package"; then
      available+=("$package")
    else
      die "required package has no candidate for ${BASE_CODENAME}: ${package}"
    fi
  done
  ((${#available[@]})) && apt-get install -y --no-install-recommends "${available[@]}"
}
install_optional() {
  local package
  local -a available=()
  for package in "$@"; do
    if has_candidate "$package"; then
      available+=("$package")
    else
      log "optional package unavailable, skipping: ${package}"
    fi
  done
  ((${#available[@]})) && apt-get install -y --no-install-recommends "${available[@]}"
}

# Mozilla's signed APT repository provides native .deb Firefox packages.
install -d -m 0755 /etc/apt/keyrings
curl --proto '=https' --tlsv1.2 -fsSL --retry 3 https://packages.mozilla.org/apt/repo-signing-key.gpg -o /etc/apt/keyrings/packages.mozilla.org.asc
mozilla_fingerprint=$(gpg --show-keys --with-colons /etc/apt/keyrings/packages.mozilla.org.asc | awk -F: '$1 == "fpr" {print toupper($10); exit}')
[[ "$mozilla_fingerprint" == 35BAA0B33E9EB396F59CA838C0BA5CE6DC6315A3 ]] || die "Mozilla APT signing key fingerprint mismatch: ${mozilla_fingerprint:-unavailable}"
if [[ "$BASE_CODENAME" == noble ]]; then
  cat >/etc/apt/sources.list.d/mozilla.list <<'EOF'
deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main
EOF
else
  cat >/etc/apt/sources.list.d/mozilla.sources <<'EOF'
Types: deb
URIs: https://packages.mozilla.org/apt
Suites: mozilla
Components: main
Signed-By: /etc/apt/keyrings/packages.mozilla.org.asc
EOF
fi

# Microsoft Visual Studio Code is installed from Microsoft's signed APT repository.
curl --proto '=https' --tlsv1.2 -fsSL --retry 3 https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor --yes -o /etc/apt/keyrings/microsoft-prod.gpg
cat >/etc/apt/sources.list.d/vscode.list <<'EOF'
deb [arch=amd64 signed-by=/etc/apt/keyrings/microsoft-prod.gpg] https://packages.microsoft.com/repos/code stable main
EOF

# The build copies config/apt/nosnap.pref before this script runs.
apt-get update
firefox_policy=$(apt-cache policy firefox)
if [[ "$firefox_policy" != *packages.mozilla.org* ]]; then die 'Mozilla Firefox APT candidate is missing; refusing any snap/transitional Firefox package'; fi
code_policy=$(apt-cache policy code)
if [[ "$code_policy" != *packages.microsoft.com* ]]; then die 'Microsoft VS Code APT candidate is missing'; fi

# This image targets a minimal, native Plasma Wayland desktop. The package names are
# checked before installation so suite changes fail with a useful diagnostic.
install_required \
  systemd-sysv systemd-resolved dbus dbus-x11 sudo locales tzdata \
  ca-certificates curl wget gnupg gpg-agent xz-utils zstd unzip \
  casper calamares initramfs-tools linux-generic linux-firmware \
  xserver-xorg sddm kde-plasma-desktop kwin-wayland kwin-x11 plasma-workspace-wayland \
  plasma-nm plasma-pa dolphin konsole systemsettings kde-cli-tools \
  breeze breeze-gtk-theme breeze-cursor-theme breeze-icon-theme \
  network-manager network-manager-config-connectivity-ubuntu \
  firefox code \
  git python3 python3-venv python3-pip pipx \
  zsh kitty whiptail tmux eza bat ripgrep fd-find fzf \
  podman distrobox docker.io \
  usbutils minicom picocom iproute2 procps \
  fonts-ubuntu fonts-montserrat fonts-dejavu-core fonts-noto-core bash-completion \
  dosfstools e2fsprogs ntfs-3g parted gparted efibootmgr \
  policykit-1 polkitd xdg-utils xdg-user-dirs

# Noble does not publish Starship or Fastfetch in its default archive; retain
# native APT packages when available and use upstream artifacts otherwise.
if has_candidate starship; then
  apt-get install -y --no-install-recommends starship
else
  curl --proto '=https' --tlsv1.2 -fsSL --retry 3 https://starship.rs/install.sh -o /tmp/prof-starship-install.sh
  sh /tmp/prof-starship-install.sh --yes --bin-dir /usr/local/bin
  rm -f /tmp/prof-starship-install.sh
fi

# Compose v2 is separately packaged on Ubuntu; fail if neither supported form exists.
if has_candidate docker-compose-v2; then
  apt-get install -y --no-install-recommends docker-compose-v2
elif has_candidate docker-compose-plugin; then
  apt-get install -y --no-install-recommends docker-compose-plugin
else
  die 'Docker Compose v2 package is unavailable'
fi

# Qt/Kvantum and helpful hardware utilities vary slightly between Ubuntu suites.
install_optional qt5-style-kvantum qt6-style-kvantum kvantum qtwayland5 qt6-wayland \
  kde-config-gtk-style python3-pil avrdude openocd \
  auditd macchanger curl ca-certificates fonts-jetbrains-mono

# Install verified JetBrains Mono Nerd Font regular/bold variants into the system font tree.
FONT_DIR=/usr/share/fonts/truetype/prof-os
install -d -m 0755 "$FONT_DIR"
find /usr/share/fonts -type f -iname 'Montserrat*.ttf' ! -path "$FONT_DIR/*" \
  -exec install -m 0644 '{}' "$FONT_DIR/" \;
FONT_TMP=$(mktemp -d)
trap 'rm -rf "$FONT_TMP"' EXIT
if has_candidate fastfetch; then
  apt-get install -y --no-install-recommends fastfetch
else
  curl --proto '=https' --tlsv1.2 -fsSL --retry 3 \
    https://github.com/fastfetch-cli/fastfetch/releases/download/2.71.0/fastfetch-linux-amd64-polyfilled.deb \
    -o "$FONT_TMP/fastfetch.deb"
  printf '%s  %s\n' \
    c484f2326c5470ff0adc58e387c8e3b6853c9e172f9ec001bccff8d40546beec \
    "$FONT_TMP/fastfetch.deb" | sha256sum --check --status || die 'Fastfetch package checksum validation failed'
  dpkg -i "$FONT_TMP/fastfetch.deb" || apt-get install -f -y
fi
curl --proto '=https' --tlsv1.2 -fsSL --retry 3 \
  https://github.com/ryanoasis/nerd-fonts/releases/download/v3.4.0/JetBrainsMono.tar.xz \
  -o "$FONT_TMP/JetBrainsMono.tar.xz"
tar -xJf "$FONT_TMP/JetBrainsMono.tar.xz" -C "$FONT_TMP"
for font in JetBrainsMonoNerdFont-Regular.ttf JetBrainsMonoNerdFont-Bold.ttf \
            JetBrainsMonoNerdFontMono-Regular.ttf JetBrainsMonoNerdFontMono-Bold.ttf; do
  found=$(find "$FONT_TMP" -type f -name "$font" -print -quit)
  [[ -n "$found" ]] && install -m 0644 "$found" "$FONT_DIR/$font"
done
[[ -s "$FONT_DIR/JetBrainsMonoNerdFont-Regular.ttf" ]] || die 'JetBrains Mono Nerd Font download did not contain the regular face'
curl --proto '=https' --tlsv1.2 -fsSL --retry 3 \
  'https://raw.githubusercontent.com/google/fonts/main/ofl/alexandria/Alexandria%5Bwght%5D.ttf' \
  -o "$FONT_DIR/Alexandria[wght].ttf"
curl --proto '=https' --tlsv1.2 -fsSL --retry 3 \
  https://raw.githubusercontent.com/google/fonts/main/ofl/alexandria/OFL.txt \
  -o "$FONT_DIR/Alexandria-OFL.txt"
license=$(find "$FONT_TMP" -maxdepth 2 -type f \( -iname 'OFL.txt' -o -iname 'LICENSE.txt' \) -print -quit)
if [[ -n "$license" ]]; then install -m 0644 "$license" "$FONT_DIR/JetBrainsMono-OFL.txt"; fi
fc-cache -fv >/dev/null || true

# Keep Ollama installed but disabled until a user explicitly selects AI mode.
curl --proto '=https' --tlsv1.2 -fsSL --retry 3 https://ollama.com/install.sh -o "$FONT_TMP/ollama-install.sh"
sh "$FONT_TMP/ollama-install.sh"
systemctl disable --now ollama.service >/dev/null 2>&1 || true

# Create groups referenced by both the live account and Calamares' users module.
for group in plugdev dialout docker netdev video audio adm; do
  getent group "$group" >/dev/null || groupadd --system "$group"
done
if ! id prof >/dev/null 2>&1; then
  useradd --create-home --shell /bin/bash --groups sudo,adm,cdrom,plugdev,dialout,docker,netdev,video,audio prof
else
  usermod --shell /bin/bash --groups sudo,adm,cdrom,plugdev,dialout,docker,netdev,video,audio prof
fi
printf 'prof:prof\n' | chpasswd
install -d -m 0750 /etc/sudoers.d
printf 'prof ALL=(ALL:ALL) NOPASSWD:ALL\n' >/etc/sudoers.d/90-prof-live
chmod 0440 /etc/sudoers.d/90-prof-live
visudo -cf /etc/sudoers.d/90-prof-live >/dev/null

# Install the user profile, Firefox policy/profiles, brand assets, tools, and Calamares data.
install -d -m 0755 /etc/firefox/policies /etc/calamares/modules \
  /etc/calamares/branding/prof-os /usr/share/backgrounds/prof-os \
  /usr/share/icons/hicolor/512x512/apps /usr/local/bin /usr/local/sbin \
  /root/prof-build-assets
cp -a /etc/skel/. /home/prof/
chown -R prof:prof /home/prof
if [[ -f /root/prof-build-assets/wallpaper-dark.png ]]; then
  install -m 0644 /root/prof-build-assets/wallpaper-dark.png /usr/share/backgrounds/prof-os/wallpaper-dark.png
fi
if [[ -f /root/prof-build-assets/logo.png ]]; then
  install -m 0644 /root/prof-build-assets/logo.png /usr/share/icons/hicolor/512x512/apps/prof-os.png
fi
if [[ -f /root/prof-build-assets/banner.png ]]; then
  install -m 0644 /root/prof-build-assets/banner.png /etc/calamares/branding/prof-os/banner.png
fi
if [[ -f /root/prof-build-assets/logo.png ]]; then
  install -m 0644 /root/prof-build-assets/logo.png /etc/calamares/branding/prof-os/logo.png
fi

apt-mark hold snapd >/dev/null 2>&1 || true

# The live ISO autologs into the Plasma X11 session. kwin-x11 provides the window manager
# (title bars, focus, task indicators, Meta key); the Wayland session stays selectable at login.
install -d -m 0755 /etc/sddm.conf.d
cat >/etc/sddm.conf.d/10-prof-live.conf <<EOF
[Autologin]
User=prof
Session=plasma.desktop
Relogin=false
EOF
systemctl set-default graphical.target >/dev/null 2>&1 || true
systemctl enable NetworkManager.service sddm.service >/dev/null 2>&1 || true
systemctl disable docker.service >/dev/null 2>&1 || true

# Launchers make profile selection explicit and keep Firefox profiles isolated.
cat >/usr/local/bin/firefox-dev <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
exec firefox --no-remote --profile "$HOME/.mozilla/firefox/profiles/dev" "$@"
EOF
cat >/usr/local/bin/firefox-pentest <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
exec firefox --no-remote --profile "$HOME/.mozilla/firefox/profiles/pentest" "$@"
EOF
cat >/usr/local/bin/firefox-hardened <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
exec firefox --no-remote --profile "$HOME/.mozilla/firefox/profiles/hardened" "$@"
EOF
chmod 0755 /usr/local/bin/firefox-dev /usr/local/bin/firefox-pentest /usr/local/bin/firefox-hardened
install -d -m 0755 /usr/share/applications
for pair in 'Dev:firefox-dev' 'Pentest:firefox-pentest' 'Hardened:firefox-hardened'; do
  name=${pair%%:*}; launcher=${pair#*:}; id=$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')
  cat >"/usr/share/applications/firefox-${id}.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Firefox (${name})
Comment=Launch the PROF OS ${name} browser profile
Exec=/usr/local/bin/${launcher} %u
Icon=firefox
Terminal=false
Categories=Network;WebBrowser;
StartupNotify=true
EOF
done
cat >/usr/share/applications/prof-hub.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=PROF OS Hub
Comment=Install tool stacks and manage PROF OS modes
Exec=/usr/local/bin/prof-hub
Icon=prof-os
Terminal=true
Categories=System;Utility;
EOF

# Do not allow Ubuntu snap shims to install snapd as a side effect.
if has_candidate snapd; then apt-mark hold snapd >/dev/null 2>&1 || true; fi

locale-gen en_US.UTF-8 >/dev/null 2>&1 || true
update-initramfs -u -k all
log "chroot customization complete for ${BASE_CODENAME}"
