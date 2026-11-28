#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'
ROOT_DIR=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
ISO=${1:-"$ROOT_DIR/out/prof-os-v2-amd64.iso"}
log() { printf '[verify] %s\n' "$*"; }
fail() { printf '[verify] FAIL: %s\n' "$*" >&2; exit 1; }
pass() { printf '[verify] PASS: %s\n' "$*"; }

required_files=(
  README.md build.sh verify.sh .github/workflows/build-iso.yml
  assets/generate-assets.py assets/source/prof-os-logo-original.png
  design/tokens.json design/build-design-system.py docs/DESIGN-SYSTEM.md docs/design-system-specimen.png
  config/icons/ProfOS/index.theme config/icons/ProfOS/scalable/apps/utilities-terminal.svg
  config/icons/taskbar/terminal.svg config/icons/taskbar/settings.svg
  config/icons/ProfOS/scalable/places/folder.svg
  config/icons/ProfOS/small/categories/applications-development.svg
  config/plasma/desktoptheme/prof-glass/metadata.json
  config/plasma/desktoptheme/prof-glass/widgets/panel-background.svg
  config/plasma/desktoptheme/prof-glass/dialogs/background.svg
  assets/generated/wallpaper-dark.png assets/generated/logo.png assets/generated/banner.png
  config/apt/nosnap.pref config/udev/99-prof-hardware.rules config/firefox/policies.json config/firefox/profiles.ini
  config/firefox/profiles/dev/user.js config/firefox/profiles/pentest/user.js config/firefox/profiles/hardened/user.js
  config/calamares/settings.conf config/calamares/modules/users.conf config/calamares/modules/unpackfs.conf
  config/calamares/modules/shellprocess-prof.conf config/calamares/branding/prof-os/branding.desc
  config/calamares/branding/prof-os/show.qml config/skel/.zshrc config/skel/.bashrc config/skel/.config/starship.toml
  config/skel/.config/kdeglobals config/skel/.config/kwinrc config/skel/.config/plasmarc
  config/skel/.config/plasmashellrc config/skel/.config/konsolerc scripts/apply-plasma-panel-insets.py
  config/plasma/layout-templates/org.kde.plasma.desktop.defaultPanel/contents/layout.js
  config/skel/.local/share/konsole/Ubuntu.profile config/skel/.local/share/konsole/Ubuntu.colorscheme
  config/skel/.local/share/color-schemes/ProfGlassDark.colors
  config/skel/.config/kitty/kitty.conf config/skel/.config/Kvantum/kvantum.kvconfig
  config/skel/.config/Kvantum/ProfFluentDark/ProfFluentDark.kvconfig
  config/skel/.config/Kvantum/ProfFluentDark/ProfFluentDark.svg
  config/skel/.config/Kvantum/ProfGlassDark/ProfGlassDark.kvconfig
  config/skel/.config/Kvantum/ProfGlassDark/ProfGlassDark.svg
  modules/dev.txt modules/ai.txt modules/hardware.txt modules/red.txt modules/blue.txt
  scripts/chroot-setup.sh scripts/prof-mode scripts/prof-subsystem scripts/prof-hub scripts/prof-post-install
)
for relative in "${required_files[@]}"; do
  [[ -s "$ROOT_DIR/$relative" ]] || fail "missing or empty required file: $relative"
done
pass 'required project files are present and nonempty'

scripts=("$ROOT_DIR/build.sh" "$ROOT_DIR/verify.sh" "$ROOT_DIR/scripts/chroot-setup.sh" "$ROOT_DIR/scripts/prof-mode" "$ROOT_DIR/scripts/prof-subsystem" "$ROOT_DIR/scripts/prof-hub" "$ROOT_DIR/scripts/prof-post-install")
for script in "${scripts[@]}"; do
  [[ -x "$script" ]] || fail "script is not executable: ${script#$ROOT_DIR/}"
  bash -n "$script" || fail "bash syntax error: ${script#$ROOT_DIR/}"
done
pass 'bash -n and executable permissions for shell scripts'

if command -v shellcheck >/dev/null 2>&1; then
  shellcheck -S warning "${scripts[@]}" || fail 'ShellCheck reported warnings/errors'
  pass 'ShellCheck'
else
  log 'SKIP: shellcheck is not installed'
fi

python3 - "$ROOT_DIR" <<'PY'
import ast, configparser, json, pathlib, subprocess, sys, tempfile
root = pathlib.Path(sys.argv[1])
py = root / "assets/generate-assets.py"
ast.parse(py.read_text(encoding="utf-8"), filename=str(py))
layout = root / "config/plasma/layout-templates/org.kde.plasma.desktop.defaultPanel/contents/layout.js"
layout_text = layout.read_text(encoding="utf-8")
for marker in (
    'var bar = new Panel;',
    'bar.location = "bottom"',
    'bar.height = 48',
    'bar.alignment = "center"',
    'start = bar.addWidget("org.profos.start")',
    'customDateFormat", "d/M/yyyy"',
):
    if marker not in layout_text:
        raise SystemExit(f"PROF OS Plasma layout is missing required styling: {marker}")
if 'dateDisplayFormat", "BelowTime"' not in layout_text or 'dateFormat", "custom"' not in layout_text:
    raise SystemExit("PROF OS Plasma clock is missing its custom date display configuration")
plasmarc = configparser.ConfigParser()
plasmarc.read(root / "config/skel/.config/plasmarc", encoding="utf-8")
panel_config = configparser.ConfigParser()
panel_config.read(root / "config/skel/.config/plasmashellrc", encoding="utf-8")
section = "PlasmaViews][Panel 2"
if section not in panel_config or panel_config.get(section, "floating", fallback=None) != "0":
    raise SystemExit(f"Plasma panel must use floating=0: {section}")
if "PlasmaViews" in plasmarc:
    raise SystemExit("panel-view preferences belong in plasmashellrc, not plasmarc")
inset_helper = root / "scripts/apply-plasma-panel-insets.py"
ast.parse(inset_helper.read_text(encoding="utf-8"), filename=str(inset_helper))
inset_text = inset_helper.read_text(encoding="utf-8")
for marker in ("if (containment.location === PlasmaCore.Types.BottomEdge)", "if (containment.location === PlasmaCore.Types.TopEdge)", "Component.onCompleted", "containment_hook"):
    if marker not in inset_text:
        raise SystemExit(f"Plasma panel inset helper is missing: {marker}")
if inset_text.count("panel.distance = 0") != 2:
    raise SystemExit("Plasma panel inset helper must set distance=0 for both top and bottom edges")
if "apply-plasma-panel-insets.py" not in (root / "build.sh").read_text(encoding="utf-8"):
    raise SystemExit("build.sh does not apply the Plasma panel inset patch")
with tempfile.TemporaryDirectory() as temp:
    fake_root = pathlib.Path(temp)
    panel_view = fake_root / "usr/share/plasma/shells/org.kde.plasma.desktop/contents/views/Panel.qml"
    panel_view.parent.mkdir(parents=True)
    panel_view.write_text("""Item {
    id: root
    property Item containment
    property bool floatingPrefix: false
    onContainmentChanged: {
        if (!containment) { return; }
        containment.parent = containmentParent;
    }
}
""", encoding="utf-8")
    subprocess.run([sys.executable, str(inset_helper), str(fake_root)], check=True, stdout=subprocess.DEVNULL)
    patched = panel_view.read_text(encoding="utf-8")
    if patched.count("PROF OS panel insets") != 1:
        raise SystemExit("Plasma panel inset helper did not apply its patch exactly once")
    if patched.count("applyProfPanelInsets();") != 1:
        raise SystemExit("Plasma panel inset hook was not merged into the existing containment handler")
    subprocess.run([sys.executable, str(inset_helper), str(fake_root)], check=True, stdout=subprocess.DEVNULL)
    patched_twice = panel_view.read_text(encoding="utf-8")
    if patched_twice.count("PROF OS panel insets") != 1:
        raise SystemExit("Plasma panel inset patch is not idempotent")
    if patched_twice.count("applyProfPanelInsets();") != 1:
        raise SystemExit("Plasma panel inset patch is not idempotent: containment hook was duplicated")
json.loads((root / "config/firefox/policies.json").read_text(encoding="utf-8"))
profiles = configparser.ConfigParser()
profiles.read(root / "config/firefox/profiles.ini", encoding="utf-8")
for name in ("Profile0", "Profile1", "Profile2"):
    if name not in profiles:
        raise SystemExit(f"Firefox profile section missing: {name}")
for relative in ("config/skel/.config/kdeglobals", "config/skel/.config/kwinrc", "config/skel/.config/plasmarc", "config/skel/.config/plasmashellrc", "config/skel/.local/share/color-schemes/ProfGlassDark.colors"):
    parsed = configparser.ConfigParser()
    if not parsed.read(root / relative, encoding="utf-8"):
        raise SystemExit(f"KDE configuration could not be read: {relative}")
konsole = configparser.ConfigParser()
if not konsole.read(root / "config/skel/.config/konsolerc", encoding="utf-8"):
    raise SystemExit("Konsole configuration could not be read")
default_profile = konsole.get("Desktop Entry", "DefaultProfile", fallback="")
if default_profile != "Ubuntu.profile":
    raise SystemExit(f"Konsole default profile must be Ubuntu.profile, got: {default_profile!r}")
profile = configparser.ConfigParser()
if not profile.read(root / "config/skel/.local/share/konsole" / default_profile, encoding="utf-8"):
    raise SystemExit("Konsole default profile could not be read")
if profile.get("General", "Command", fallback="") != "/bin/bash":
    raise SystemExit("Konsole default profile must launch /bin/bash")
if profile.get("General", "Directory", fallback="") != "~":
    raise SystemExit("Konsole default profile must start in the user's home directory")
if profile.get("Appearance", "Font", fallback="").split(",", 1)[0] != "Ubuntu Mono":
    raise SystemExit("Konsole default profile must use Ubuntu Mono")
color_scheme = profile.get("Appearance", "ColorScheme", fallback="")
if color_scheme != "Ubuntu":
    raise SystemExit(f"Konsole default profile must use the Ubuntu color scheme, got: {color_scheme!r}")
scheme = configparser.ConfigParser()
scheme_path = root / "config/skel/.local/share/konsole" / f"{color_scheme}.colorscheme"
if not scheme.read(scheme_path, encoding="utf-8"):
    raise SystemExit(f"Konsole color scheme could not be read: {scheme_path}")
if "Aubergine" not in scheme.get("General", "Description", fallback="") or scheme.get("Background", "Color", fallback="") != "48,10,36":
    raise SystemExit("Konsole Ubuntu color scheme must use the Aubergine background")
PY
pass 'Python syntax, Firefox JSON, profile index, and Konsole defaults'

python3 - "$ROOT_DIR" <<'PY'
import pathlib, sys
import yaml
root = pathlib.Path(sys.argv[1])
files = [
    root / ".github/workflows/build-iso.yml",
    root / "config/calamares/settings.conf",
    root / "config/calamares/modules/users.conf",
    root / "config/calamares/modules/unpackfs.conf",
    root / "config/calamares/modules/shellprocess-prof.conf",
    root / "config/calamares/branding/prof-os/branding.desc",
]
for path in files:
    value = yaml.safe_load(path.read_text(encoding="utf-8"))
    if not isinstance(value, dict):
        raise SystemExit(f"expected a YAML mapping: {path}")
settings = yaml.safe_load((root / "config/calamares/settings.conf").read_text(encoding="utf-8"))
users = yaml.safe_load((root / "config/calamares/modules/users.conf").read_text(encoding="utf-8"))
if users.get("user", {}).get("shell") != "/bin/bash":
    raise SystemExit("Calamares user shell must default to /bin/bash")
sequence = settings.get("sequence", [])
if not any("unpackfs" in phase.get("exec", []) for phase in sequence if isinstance(phase, dict)):
    raise SystemExit("Calamares sequence has no unpackfs step")
if not any("shellprocess@prof" in phase.get("exec", []) for phase in sequence if isinstance(phase, dict)):
    raise SystemExit("Calamares sequence has no PROF cleanup instance")
PY
pass 'GitHub Actions and Calamares YAML plus required installer steps'

python3 - "$ROOT_DIR" <<'PY'
from PIL import Image
import pathlib, sys, xml.etree.ElementTree as ET
root = pathlib.Path(sys.argv[1])
expected = {"wallpaper-dark.png": (3840, 2160), "logo.png": (512, 512), "banner.png": (1920, 480)}
for name, size in expected.items():
    path = root / "assets/generated" / name
    with Image.open(path) as image:
        image.verify()
    with Image.open(path) as image:
        if image.size != size:
            raise SystemExit(f"{name}: expected {size}, got {image.size}")
ET.parse(root / "config/skel/.config/Kvantum/ProfGlassDark/ProfGlassDark.svg")
for icon in ("terminal.svg", "settings.svg"):
    ET.parse(root / "config/icons/taskbar" / icon)
PY
pass 'PNG assets, dimensions, Kvantum theme SVG, and taskbar SVG XML'

python3 - "$ROOT_DIR" <<'PY'
import configparser, json, pathlib, subprocess, sys, tempfile, shutil, xml.etree.ElementTree as ET
root = pathlib.Path(sys.argv[1])
tokens = json.loads((root / "design/tokens.json").read_text(encoding="utf-8"))
def lum(h):
    h = h.lstrip("#")[:6]
    def f(v):
        v = int(v, 16) / 255
        return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = f(h[0:2]), f(h[2:4]), f(h[4:6])
    return 0.2126 * r + 0.7152 * g + 0.0722 * b
def ratio(a, b):
    la, lb = sorted((lum(a), lum(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)
c = tokens["color"]
for fg, bg, minimum in (
    (c["text"]["primary"], c["surface"]["base"], 7.0),
    (c["text"]["secondary"], c["surface"]["base"], 4.5),
    (c["text"]["secondary"], c["surface"]["overlay"], 4.5),
    (c["text"]["on-accent"], c["accent"]["primary"], 4.5),
):
    if ratio(fg, bg) < minimum:
        raise SystemExit(f"design token contrast {fg} on {bg} is below {minimum}:1")
theme = root / "config/icons/ProfOS"
index = configparser.ConfigParser()
index.read(theme / "index.theme", encoding="utf-8")
if index["Icon Theme"]["Name"] != "ProfOS" or "breeze-dark" not in index["Icon Theme"]["Inherits"]:
    raise SystemExit("ProfOS icon theme index is invalid")
svgs = sorted(theme.glob("*/*/*.svg"))
if len(svgs) < 150:
    raise SystemExit(f"ProfOS icon theme is incomplete: {len(svgs)} icons")
for svg in svgs:
    ET.parse(svg)
needed_icons = ["apps/prof-hub", "apps/utilities-terminal", "apps/system-file-manager", "apps/code", "apps/preferences-system",
                "apps/applications-all", "places/folder", "places/user-home", "places/user-trash", "devices/computer"]
needed_icons += [f"categories/applications-{c}" for c in ("development", "internet", "system", "utilities", "office",
                 "multimedia", "graphics", "games", "education", "science", "other", "network")]
for needed in needed_icons:
    for tier in ("scalable", "small"):
        if not (theme / tier / f"{needed}.svg").is_file():
            raise SystemExit(f"ProfOS icon missing: {tier}/{needed}")
plasma = root / "config/plasma/desktoptheme/prof-glass"
meta = json.loads((plasma / "metadata.json").read_text(encoding="utf-8"))
if meta["KPlugin"]["Id"] != "prof-glass":
    raise SystemExit("PROF Glass Plasma theme metadata id is wrong")
frame_parts = ("topleft", "top", "topright", "left", "center", "right", "bottomleft", "bottom", "bottomright")
for rel, prefixes in (("widgets/panel-background.svg", ("", "mask-")), ("dialogs/background.svg", ("", "mask-")),
                      ("widgets/tooltip.svg", ("",)), ("widgets/tasks.svg", ("normal-", "hover-", "focus-", "attention-", "minimized-")),
                      ("widgets/viewitem.svg", ("hover-", "selected-", "selected+hover-"))):
    ids = {el.get("id") for el in ET.parse(plasma / rel).iter() if el.get("id")}
    for prefix in prefixes:
        for part in frame_parts:
            if prefix + part not in ids:
                raise SystemExit(f"PROF Glass {rel} lacks frame element {prefix}{part}")
        if "stroke=" in (plasma / rel).read_text(encoding="utf-8"):
            raise SystemExit(f"PROF Glass {rel} uses strokes; Qt inflates stretched slice bounds (seams)")
        if "hint-stretch-borders" not in ids:
            raise SystemExit(f"PROF Glass {rel} lacks hint-stretch-borders (tiled borders show seams)")
        if not prefix.startswith("mask") and prefix + "hint-top-margin" not in ids:
            raise SystemExit(f"PROF Glass {rel} lacks margin hints for prefix '{prefix}'")
plasmarc_theme = configparser.ConfigParser()
plasmarc_theme.read(root / "config/skel/.config/plasmarc", encoding="utf-8")
if plasmarc_theme["Theme"]["name"] != "prof-glass":
    raise SystemExit("plasmarc does not select the PROF Glass Plasma theme")
kdeglobals = configparser.ConfigParser()
kdeglobals.read(root / "config/skel/.config/kdeglobals", encoding="utf-8")
if kdeglobals["Icons"]["Theme"] != "ProfFluent":
    raise SystemExit("kdeglobals does not select the ProfFluent icon theme")
kvantum = configparser.ConfigParser()
kvantum.read(root / "config/skel/.config/Kvantum/kvantum.kvconfig", encoding="utf-8")
if kvantum.get("General", "theme", fallback="") != "ProfFluentDark":
    raise SystemExit("Kvantum does not select the ProfFluentDark theme")
# Generated design outputs must be in sync with tokens.json.
tmp = pathlib.Path(tempfile.mkdtemp())
try:
    shutil.copytree(root / "design", tmp / "design")
    (tmp / "config/skel/.local/share/color-schemes").mkdir(parents=True)
    (tmp / "config/skel/.config/Kvantum/ProfGlassDark").mkdir(parents=True)
    subprocess.run([sys.executable, str(tmp / "design/build-design-system.py")], check=True, stdout=subprocess.DEVNULL)
    for rel in ("config/skel/.local/share/color-schemes/ProfGlassDark.colors", "config/skel/.config/Kvantum/ProfGlassDark/ProfGlassDark.kvconfig",
                "config/icons/ProfOS/scalable/apps/code.svg", "config/icons/ProfOS/small/categories/applications-system.svg",
                "config/icons/ProfOS/index.theme", "config/plasma/desktoptheme/prof-glass/widgets/panel-background.svg",
                "config/plasma/desktoptheme/prof-glass/widgets/tasks.svg", "docs/DESIGN-SYSTEM.md"):
        if (tmp / rel).read_bytes() != (root / rel).read_bytes():
            raise SystemExit(f"generated design output is stale (run design/build-design-system.py): {rel}")
finally:
    shutil.rmtree(tmp, ignore_errors=True)
PY
pass 'design tokens: contrast, ProfOS icons (2 tiers, categories), PROF Glass Plasma theme, outputs in sync'

"$ROOT_DIR/scripts/prof-mode" --help >/dev/null
"$ROOT_DIR/scripts/prof-subsystem" --help >/dev/null
"$ROOT_DIR/scripts/prof-hub" --help >/dev/null
mode_status=$(PROF_MODE_STATE_FILE="$ROOT_DIR/.verify-mode-state" "$ROOT_DIR/scripts/prof-mode" status 2>&1)
rm -f "$ROOT_DIR/.verify-mode-state"
printf '%s\n' "$mode_status" | grep -q 'active mode: CORE' || fail 'prof-mode does not default to CORE'
mock_dir=$(mktemp -d)
lite_state=$(mktemp)
lite_log=$(mktemp)
cat >"$mock_dir/kwriteconfig6" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$PROF_KWRITE_LOG"
EOF
chmod 0755 "$mock_dir/kwriteconfig6"
env -u DBUS_SESSION_BUS_ADDRESS PROF_KWRITE_LOG="$lite_log" PROF_LITE_STATE_FILE="$lite_state" \
  PATH="$mock_dir:/usr/bin:/bin" "$ROOT_DIR/scripts/prof-mode" lite >/dev/null 2>&1
env -u DBUS_SESSION_BUS_ADDRESS PROF_KWRITE_LOG="$lite_log" PROF_LITE_STATE_FILE="$lite_state" \
  PATH="$mock_dir:/usr/bin:/bin" "$ROOT_DIR/scripts/prof-mode" lite >/dev/null 2>&1
grep -q -- '--group Plugins --key blurEnabled false' "$lite_log" || fail 'lite mode did not disable blur'
grep -q -- '--group KDE --key AnimationDurationFactor 0' "$lite_log" || fail 'lite mode did not disable animations'
grep -q -- '--group Plugins --key blurEnabled true' "$lite_log" || fail 'lite mode did not restore blur'
grep -q -- '--group KDE --key AnimationDurationFactor 1' "$lite_log" || fail 'lite mode did not restore animation speed'
rm -rf "$mock_dir" "$lite_state" "$lite_log"
pass 'non-root CLI help, status, and lite-mode unit smoke tests'

if [[ ! -f "$ISO" ]]; then
  log 'ISO absent; source validation completed'
  exit 0
fi
[[ -s "$ISO" ]] || fail 'ISO is empty'
[[ -s "$ISO.sha256" ]] || fail 'ISO checksum file is missing'
(cd "$(dirname -- "$ISO")" && sha256sum -c "$(basename -- "$ISO").sha256") || fail 'ISO SHA-256 mismatch'
pass 'ISO SHA-256'

command -v xorriso >/dev/null 2>&1 || fail 'xorriso is required to inspect the ISO'
listing=$(xorriso -indev "$ISO" -ls /casper 2>&1) || fail 'xorriso could not open ISO'
printf '%s\n' "$listing" | grep -q 'filesystem.squashfs' || fail 'casper/filesystem.squashfs is missing'
printf '%s\n' "$listing" | grep -q 'vmlinuz' || fail 'casper/vmlinuz is missing'
printf '%s\n' "$listing" | grep -q 'initrd' || fail 'casper/initrd is missing'
pass 'ISO contains casper squashfs, kernel, and initrd'

if command -v qemu-system-x86_64 >/dev/null 2>&1; then
  qemu_log=$(mktemp)
  qemu_cmd=(qemu-system-x86_64 -m 4096 -smp 4 -cdrom "$ISO" -boot d -display none -serial stdio -monitor none -no-reboot)
  if [[ -e /dev/kvm && -r /dev/kvm && -w /dev/kvm ]]; then qemu_cmd+=(-enable-kvm); else qemu_cmd+=(-machine accel=tcg); fi
  set +e
  timeout --foreground 360 "${qemu_cmd[@]}" >"$qemu_log" 2>&1
  qemu_status=$?
  set -e
  if grep -Eqi 'Linux version|Kernel command line|systemd\[[0-9]+\]|Reached target|prof-os login:' "$qemu_log"; then
    pass 'QEMU reached a boot-progress marker or live login prompt (360-second smoke window)'
  else
    cat "$qemu_log" >&2
    rm -f "$qemu_log"
    fail "QEMU did not report kernel boot progress (exit ${qemu_status})"
  fi
  rm -f "$qemu_log"
else
  log 'SKIP: QEMU is not installed; ISO structure and checksum will still be verified'
fi
log 'all applicable verification checks passed'
