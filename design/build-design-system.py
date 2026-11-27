#!/usr/bin/env python3
"""Generate the PROF design system outputs from design/tokens.json.

Outputs (all deterministic, no timestamps):
  config/skel/.local/share/color-schemes/ProfGlassDark.colors
  config/skel/.config/Kvantum/ProfGlassDark/ProfGlassDark.kvconfig
  config/icons/ProfOS/index.theme + scalable/{apps,places}/*.svg
  docs/DESIGN-SYSTEM.md
  docs/design-system-specimen.png   (only with --specimen; needs rsvg-convert + Pillow)
"""
from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
T = json.loads((ROOT / "design" / "tokens.json").read_text(encoding="utf-8"))
C = T["color"]
ICON = T["icon"]


def rgb(hex_color: str) -> str:
    h = hex_color.lstrip("#")
    return f"{int(h[0:2], 16)},{int(h[2:4], 16)},{int(h[4:6], 16)}"


def hex6(hex_color: str) -> str:
    return "#" + hex_color.lstrip("#")[:6].upper()


# --------------------------------------------------------------------------- colors
def build_color_scheme() -> str:
    s, t, a, st = C["surface"], C["text"], C["accent"], C["status"]

    def block(name: str, bg: str, alt: str, fg: str = t["primary"], active: str = a["primary"]) -> str:
        return (
            f"[Colors:{name}]\n"
            f"BackgroundAlternate={rgb(alt)}\nBackgroundNormal={rgb(bg)}\n"
            f"DecorationFocus={rgb(a['primary'])}\nDecorationHover={rgb(a['tertiary'])}\n"
            f"ForegroundActive={rgb(active)}\nForegroundInactive={rgb(t['secondary'])}\n"
            f"ForegroundLink={rgb(a['primary'])}\nForegroundNegative={rgb(st['danger'])}\n"
            f"ForegroundNeutral={rgb(st['warning'])}\nForegroundNormal={rgb(fg)}\n"
            f"ForegroundPositive={rgb(st['success'])}\nForegroundVisited={rgb(a['secondary'])}\n"
        )

    sel = (
        "[Colors:Selection]\n"
        f"BackgroundAlternate={rgb(a['secondary'])}\nBackgroundNormal={rgb(a['primary'])}\n"
        f"DecorationFocus={rgb(a['primary'])}\nDecorationHover={rgb(a['tertiary'])}\n"
        f"ForegroundActive={rgb(t['on-accent'])}\nForegroundInactive={rgb(t['on-accent'])}\n"
        f"ForegroundLink={rgb(t['on-accent'])}\nForegroundNegative={rgb(st['danger'])}\n"
        f"ForegroundNeutral={rgb(st['warning'])}\nForegroundNormal={rgb(t['on-accent'])}\n"
        f"ForegroundPositive={rgb(st['success'])}\nForegroundVisited={rgb(t['on-accent'])}\n"
    )
    parts = [
        "[General]\nName=ProfGlassDark\nColorScheme=ProfGlassDark\n\n[KDE]\ncontrast=4\n",
        block("Button", s["overlay"], s["raised"]),
        block("Complementary", s["base"], s["raised"], active=a["secondary"]),
        block("Header", s["raised"], s["base"]),
        sel,
        block("Tooltip", s["raised"], s["overlay"]),
        block("View", s["raised"], s["overlay"]),
        block("Window", s["base"], s["raised"]),
        (
            "[WM]\n"
            f"activeBackground={rgb(s['raised'])}\nactiveForeground={rgb(t['primary'])}\n"
            f"inactiveBackground={rgb(s['base'])}\ninactiveForeground={rgb(t['secondary'])}\n"
        ),
    ]
    return "\n".join(parts)


def build_kvantum() -> str:
    s, t, a = C["surface"], C["text"], C["accent"]
    return f"""[General]
author=PROF OS
comment=PROF Design System {T['version']} - dark glass
name=ProfGlassDark
translucent_windows=true
left_click_change_tab=false

[About]
Description=PROF OS v2 dark glass theme

[ColorScheme]
window.color={hex6(s['base'])}
window.text.color={hex6(t['primary'])}
base.color={hex6(s['raised'])}
base.text.color={hex6(t['primary'])}
alt.base.color={hex6(s['overlay'])}
alternate.base.color={hex6(s['overlay'])}
button.color={hex6(s['overlay'])}
button.text.color={hex6(t['primary'])}
highlight.color={hex6(a['primary'])}
highlight.text.color={hex6(t['on-accent'])}
link.color={hex6(a['primary'])}
link.visited.color={hex6(a['secondary'])}
mid.color={hex6(t['secondary'])}
shadow.color={hex6(s['base'])}

[Hacks]
transparent_dolphin_view=false
blur_translucent=true
respect_DE=true

[PanelButtonCommand]
left=0
right=0

[Size]
default_size=1

[Compositing]
shadow_size=8
shadow_strength=35
"""


# --------------------------------------------------------------------------- icons
STROKE = ICON["stroke"]

GLYPHS: dict[str, str] = {
    "terminal": '<rect x="2.5" y="4.5" width="19" height="15" rx="3"/><polyline points="7 9.5 10.5 12 7 14.5"/><line x1="12.5" y1="15" x2="17" y2="15"/>',
    "files": '<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>',
    "tune": '<line x1="4" y1="7" x2="20" y2="7"/><line x1="4" y1="12" x2="20" y2="12"/><line x1="4" y1="17" x2="20" y2="17"/>'
            '<circle cx="9" cy="7" r="2" fill="{tile}"/><circle cx="15.5" cy="12" r="2" fill="{tile}"/><circle cx="8" cy="17" r="2" fill="{tile}"/>',
    "package": '<path d="M12 3l8 4.5v9L12 21l-8-4.5v-9z"/><path d="M4 7.5l8 4.5 8-4.5"/><line x1="12" y1="12" x2="12" y2="21"/>',
    "code": '<polyline points="8 7 3 12 8 17"/><polyline points="16 7 21 12 16 17"/><line x1="13.5" y1="5" x2="10.5" y2="19"/>',
    "editor": '<path d="M6 3h8l5 5v13H6z"/><path d="M14 3v5h5"/><line x1="9" y1="13" x2="16" y2="13"/><line x1="9" y1="17" x2="14" y2="17"/>',
    "layers": '<polygon points="12 3 21 8 12 13 3 8"/><polyline points="3 12 12 17 21 12"/><polyline points="3 16 12 21 21 16"/>',
    "globe": '<circle cx="12" cy="12" r="9"/><ellipse cx="12" cy="12" rx="4" ry="9"/><line x1="3" y1="12" x2="21" y2="12"/>',
    "hub": '<rect x="4" y="4" width="7" height="7" rx="2"/><rect x="13" y="4" width="7" height="7" rx="2"/><rect x="4" y="13" width="7" height="7" rx="2"/><rect x="13" y="13" width="7" height="7" rx="2"/>',
    "activity": '<polyline points="3 12 7 12 10 5 14 19 17 12 21 12"/>',
    "home": '<path d="M4 11l8-7 8 7"/><path d="M6 10v10h12V10"/><path d="M10 20v-6h4v6"/>',
    "desktop": '<rect x="3" y="4" width="18" height="12" rx="2"/><line x1="8" y1="20" x2="16" y2="20"/><line x1="12" y1="16" x2="12" y2="20"/>',
    "trash": '<line x1="4" y1="7" x2="20" y2="7"/><path d="M9 7V4h6v3"/><path d="M6 7l1 13h10l1-13"/><line x1="10" y1="11" x2="10" y2="16"/><line x1="14" y1="11" x2="14" y2="16"/>',
    "download": '<line x1="12" y1="4" x2="12" y2="15"/><polyline points="7 11 12 16 17 11"/><line x1="5" y1="20" x2="19" y2="20"/>',
    "image": '<rect x="3" y="5" width="18" height="14" rx="2"/><circle cx="9" cy="10" r="1.5"/><path d="M4 18l5-5 4 4 3-3 4 4"/>',
    "music": '<path d="M9 18V5l11-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="17" cy="16" r="3"/>',
    "video": '<rect x="3" y="6" width="18" height="12" rx="2"/><path d="M10 9.5v5l4.5-2.5z"/>',
    "braces": '<path d="M8 4c-2 0-3 1-3 3v2c0 1.5-1 3-2.5 3C4 12 5 13.5 5 15v2c0 2 1 3 3 3"/>'
              '<path d="M16 4c2 0 3 1 3 3v2c0 1.5 1 3 2.5 3-1.5 0-2.5 1.5-2.5 3v2c0 2-1 3-3 3"/>',
    "toolbox": '<rect x="3" y="8" width="18" height="12" rx="2"/><path d="M9 8V5h6v3"/><line x1="3" y1="13" x2="21" y2="13"/><line x1="12" y1="11.5" x2="12" y2="14.5"/>',
    "chip": '<rect x="6" y="6" width="12" height="12" rx="2"/><rect x="9.5" y="9.5" width="5" height="5" rx="1"/>'
            '<path d="M9 3v3M12 3v3M15 3v3M9 18v3M12 18v3M15 18v3M3 9h3M3 12h3M3 15h3M18 9h3M18 12h3M18 15h3"/>',
    "briefcase": '<rect x="3" y="7" width="18" height="13" rx="2"/><path d="M9 7V5a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v2"/><line x1="3" y1="12.5" x2="21" y2="12.5"/>',
    "play": '<circle cx="12" cy="12" r="9"/><path d="M10 8.5v7l6-3.5z"/>',
    "pen": '<path d="M12 19l7-7 3 3-7 7z"/><path d="M18 13l-1.5-7.5L2 2l3.5 14.5L13 18z"/><line x1="2" y1="2" x2="9.6" y2="9.6"/><circle cx="11" cy="11" r="2"/>',
    "gamepad": '<rect x="2.5" y="7" width="19" height="11" rx="5.5"/><path d="M7.5 10.5v4M5.5 12.5h4"/><circle cx="15.5" cy="11.5" r="0.9"/><circle cx="17.5" cy="13.5" r="0.9"/>',
    "cap": '<path d="M2 9l10-5 10 5-10 5z"/><path d="M6 11v5c0 1.5 3 3 6 3s6-1.5 6-3v-5"/><line x1="22" y1="9" x2="22" y2="15"/>',
    "flask": '<line x1="9" y1="3" x2="15" y2="3"/><path d="M10 3v6l-5 9a2 2 0 0 0 1.8 3h10.4a2 2 0 0 0 1.8-3l-5-9V3"/><line x1="7.5" y1="15" x2="16.5" y2="15"/>',
    "dots": '<circle cx="6" cy="12" r="1.6"/><circle cx="12" cy="12" r="1.6"/><circle cx="18" cy="12" r="1.6"/>',
    "nodes": '<circle cx="12" cy="5" r="2.5"/><circle cx="5" cy="19" r="2.5"/><circle cx="19" cy="19" r="2.5"/><path d="M10.8 7.2L6.2 16.8M13.2 7.2l4.6 9.6M7.5 19h9"/>',
    "star": '<polygon points="12 3 14.8 8.8 21 9.6 16.5 14 17.6 20.2 12 17.2 6.4 20.2 7.5 14 3 9.6 9.2 8.8"/>',
    "person": '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="7.5" r="1.3"/><path d="M7.5 10.5l4.5 1 4.5-1M12 11.5v3l-2.5 4M12 14.5l2.5 4"/>',
    "mouse": '<rect x="6" y="3" width="12" height="18" rx="6"/><line x1="12" y1="7" x2="12" y2="10"/>',
    "calendar": '<rect x="3" y="5" width="18" height="16" rx="2"/><line x1="3" y1="10" x2="21" y2="10"/><line x1="8" y1="3" x2="8" y2="7"/><line x1="16" y1="3" x2="16" y2="7"/>',
    "harddisk": '<rect x="3" y="13" width="18" height="7" rx="2"/><path d="M5 13l2.5-8h9l2.5 8"/><circle cx="17" cy="16.5" r="0.8"/>',
    "usb": '<rect x="7" y="10" width="10" height="11" rx="2"/><path d="M9 10V4h6v6"/><line x1="11" y1="6.5" x2="11" y2="7.5"/><line x1="13" y1="6.5" x2="13" y2="7.5"/>',
}

# glyph -> icon names (application icons)
APPS: dict[str, list[str]] = {
    "terminal": ["utilities-terminal", "org.kde.konsole", "konsole", "kitty", "terminal"],
    "files": ["system-file-manager", "org.kde.dolphin", "dolphin"],
    "tune": ["preferences-system", "systemsettings", "org.kde.systemsettings"],
    "package": ["org.kde.discover", "plasmadiscover", "system-software-install"],
    "code": ["code", "visual-studio-code", "com.visualstudio.code", "vscode"],
    "editor": ["org.kde.kate", "kate", "accessories-text-editor", "text-editor"],
    "layers": ["docker", "docker-desktop", "podman"],
    "globe": ["web-browser"],
    "hub": ["prof-hub", "applications-all"],
    "activity": ["utilities-system-monitor", "org.kde.plasma-systemmonitor", "ksysguard"],
    "calendar": ["office-calendar", "org.kde.korganizer"],
}
# menu category icons (Kickoff sidebar, application menus)
CATEGORIES: dict[str, list[str]] = {
    "braces": ["applications-development"],
    "code": ["applications-development-web"],
    "globe": ["applications-internet", "applications-development-translation"],
    "nodes": ["applications-network"],
    "chip": ["applications-system"],
    "toolbox": ["applications-utilities", "applications-accessories"],
    "briefcase": ["applications-office"],
    "play": ["applications-multimedia"],
    "pen": ["applications-graphics"],
    "gamepad": ["applications-games", "applications-games-arcade", "applications-games-board", "applications-games-card",
                "applications-games-children", "applications-games-logic", "applications-games-strategy"],
    "cap": ["applications-education", "applications-education-language", "applications-education-mathematics",
            "applications-education-miscellaneous"],
    "flask": ["applications-science"],
    "dots": ["applications-other"],
    "star": ["applications-toys"],
    "person": ["preferences-desktop-accessibility"],
    "mouse": ["preferences-desktop-peripherals"],
}
DEVICES: dict[str, list[str]] = {
    "desktop": ["computer", "video-display"],
    "harddisk": ["drive-harddisk", "drive-harddisk-root"],
    "usb": ["drive-removable-media", "media-removable", "drive-removable-media-usb"],
    "nodes": ["network-workgroup", "network-server"],
}
# glyph-tile places icons
PLACES_TILE: dict[str, list[str]] = {
    "home": ["user-home"],
    "desktop": ["user-desktop"],
    "trash": ["user-trash"],
}
# folder emblems
FOLDERS: dict[str, list[str]] = {
    "": ["folder"],
    "editor": ["folder-documents"],
    "download": ["folder-download"],
    "image": ["folder-pictures"],
    "music": ["folder-music"],
    "video": ["folder-videos"],
    "code": ["folder-development", "folder-code"],
}


def defs(canvas: int = 48) -> str:
    s, a = C["surface"], C["accent"]
    return (
        "<defs>"
        f'<linearGradient id="tile" x1="0" y1="0" x2="0" y2="{canvas}" gradientUnits="userSpaceOnUse">'
        f'<stop offset="0" stop-color="{hex6(s["high"])}"/><stop offset="1" stop-color="{hex6(s["base"])}"/></linearGradient>'
        f'<linearGradient id="accent" x1="0" y1="0" x2="24" y2="24" gradientUnits="userSpaceOnUse">'
        f'<stop offset="0" stop-color="{hex6(a["tertiary"])}"/><stop offset="0.55" stop-color="{hex6(a["primary"])}"/>'
        f'<stop offset="1" stop-color="{hex6(a["secondary"])}"/></linearGradient>'
        "</defs>"
    )


def glyph_group(glyph: str, transform: str, stroke: float = STROKE) -> str:
    body = GLYPHS[glyph].replace("{tile}", hex6(C["surface"]["overlay"]))
    return (
        f'<g transform="{transform}" fill="none" stroke="url(#accent)" stroke-width="{stroke}" '
        f'stroke-linecap="round" stroke-linejoin="round">{body}</g>'
    )


def app_icon(glyph: str) -> str:
    r = ICON["tile-radius"]
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">{defs()}'
        f'<rect x="2" y="2" width="44" height="44" rx="{r}" fill="url(#tile)"/>'
        f'<rect x="2.5" y="2.5" width="43" height="43" rx="{r - 0.5}" fill="none" stroke="#FFFFFF" stroke-opacity="0.14"/>'
        f'<path d="M5 9.5A7 7 0 0 1 12 4h24a7 7 0 0 1 7 5.5" fill="none" stroke="#FFFFFF" stroke-opacity="0.10"/>'
        f"{glyph_group(glyph, 'translate(12 12)')}</svg>\n"
    )


def folder_icon(emblem: str) -> str:
    s = C["surface"]
    body = (
        f'<path d="M5 13a3 3 0 0 1 3-3h10l4 4h18a3 3 0 0 1 3 3v19a3 3 0 0 1-3 3H8a3 3 0 0 1-3-3z" '
        f'fill="url(#tile)" stroke="#FFFFFF" stroke-opacity="0.14"/>'
        f'<path d="M5.5 17.5h37" stroke="url(#accent)" stroke-opacity="0.85" stroke-width="1.5" fill="none" stroke-linecap="round"/>'
    )
    mark = glyph_group(emblem, "translate(15.6 19.6) scale(0.7)") if emblem else ""
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">{defs()}{body}{mark}</svg>\n'


# Small (16-32 px) variants: tighter tile padding and a heavier stroke so glyphs stay crisp
# in sidebars, menus, and lists instead of being thin, scaled-down 48 px artwork.
SMALL_STROKE = 2.2  # in 24-grid glyph units; renders at ~1.55 px on a 24 px canvas


def app_icon_small(glyph: str) -> str:
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">{defs(24)}'
        '<rect x="1" y="1" width="22" height="22" rx="6" fill="url(#tile)"/>'
        '<rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill="none" stroke="#FFFFFF" stroke-opacity="0.16"/>'
        f"{glyph_group(glyph, 'translate(3.6 3.6) scale(0.7)', SMALL_STROKE)}</svg>\n"
    )


def folder_icon_small(emblem: str) -> str:
    del emblem  # emblems are omitted at small sizes for legibility
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">{defs(24)}'
        '<path d="M2 6.5A1.5 1.5 0 0 1 3.5 5h5l2 2h10A1.5 1.5 0 0 1 22 8.5v10a1.5 1.5 0 0 1-1.5 1.5h-17A1.5 1.5 0 0 1 2 18.5z" '
        'fill="url(#tile)" stroke="#FFFFFF" stroke-opacity="0.18"/>'
        '<g transform="scale(2)"><line x1="1.4" y1="4.6" x2="10.6" y2="4.6" stroke="url(#accent)" stroke-width="0.7" stroke-linecap="round"/></g>'
        "</svg>\n"
    )



# --------------------------------------------------------------------------- status (tray) icons
# Monochrome Windows 11-style status glyphs for the taskbar tray: network, Wi-Fi and volume.
# Drawn on a 24 px grid with a 1.8 px round stroke; no red "error" colors - states are shown with
# shape and opacity so a disconnected VM or laptop does not look broken.
_ST_INK = "#EAF1FB"
def _st_svg(body: str) -> str:
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">'
        f'<g fill="none" stroke="{_ST_INK}" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">{body}</g></svg>\n'
    )
_SPK = f'<path d="M3.5 9.6h3.4L12 5.4v13.2l-5.1-4.2H3.5z" fill="{_ST_INK}" stroke-width="1.2"/>'
def _volume(level: str) -> str:
    if level == "muted":
        return _SPK + '<path d="M15.6 9.6l5 4.8M20.6 9.6l-5 4.8"/>'
    arcs = {"low": ['<path d="M15.2 9.6a3.6 3.6 0 0 1 0 4.8"/>'],
            "medium": ['<path d="M15.2 9.6a3.6 3.6 0 0 1 0 4.8"/>', '<path d="M17.6 7.3a7 7 0 0 1 0 9.4"/>'],
            "high": ['<path d="M15.2 9.6a3.6 3.6 0 0 1 0 4.8"/>', '<path d="M17.6 7.3a7 7 0 0 1 0 9.4"/>',
                     '<path d="M20 5a10.3 10.3 0 0 1 0 14"/>']}[level]
    return _SPK + "".join(arcs)
_GLOBE = ('<circle cx="12" cy="12" r="8.2"/><path d="M3.8 12h16.4"/>'
          '<path d="M12 3.8c2.5 2.4 3.7 5.1 3.7 8.2s-1.2 5.8-3.7 8.2c-2.5-2.4-3.7-5.1-3.7-8.2S9.5 6.2 12 3.8z"/>')
def _wifi(level: int, slash: bool = False) -> str:
    arcs = ["M9.2 15.6a4 4 0 0 1 5.6 0", "M6.4 12.8a8 8 0 0 1 11.2 0", "M3.6 10a12 12 0 0 1 16.8 0"]
    out = '<circle cx="12" cy="18.4" r="1.15" fill="%s" stroke="none"/>' % _ST_INK
    for i, d in enumerate(arcs):
        op = 1 if i < level else 0.28
        out += f'<path d="{d}" opacity="{op}"/>'
    if slash:
        out += '<path d="M4 4l16 16"/>'
    return out
def _status_icons() -> dict[str, str]:
    icons: dict[str, str] = {}
    for lvl in ("low", "medium", "high", "muted"):
        body = _st_svg(_volume(lvl))
        for n in (f"audio-volume-{lvl}", f"audio-volume-{lvl}-symbolic", f"audio-volume-{lvl}-panel"):
            icons[n] = body
    for n in ("network-wired", "network-wired-activated", "network-wired-symbolic", "network-connect",
              "network-wired-activated-symbolic", "network-transmit-receive", "network-idle"):
        icons[n] = _st_svg(_GLOBE)
    off = _st_svg('<g opacity="0.55">' + _GLOBE + "</g>" + '<path d="M5 5l14 14"/>')
    for n in ("network-wired-disconnected", "network-wired-unavailable", "network-offline", "network-disconnect",
              "network-error", "network-wired-disconnected-symbolic", "network-offline-symbolic",
              "network-wireless-disconnected", "network-wireless-offline", "network-unavailable"):
        icons[n] = off
    levels = {"excellent": 3, "good": 3, "ok": 2, "weak": 1, "none": 0}
    for name, lv in levels.items():
        body = _st_svg(_wifi(lv))
        for n in (f"network-wireless-signal-{name}", f"network-wireless-signal-{name}-symbolic",
                  f"network-wireless-signal-{name}-secure"):
            icons[n] = body
    for pct, lv in ((100, 3), (80, 3), (60, 2), (40, 2), (20, 1), (0, 0)):
        body = _st_svg(_wifi(lv))
        for n in (f"network-wireless-{pct}", f"network-wireless-connected-{pct}", f"network-wireless-{pct}-symbolic"):
            icons[n] = body
    icons["network-wireless"] = icons["network-wireless-connected"] = icons["network-wireless-activated"] = _st_svg(_wifi(3))
    return icons

def build_icon_theme(out: Path) -> list[str]:
    if out.exists():
        shutil.rmtree(out)
    names: list[str] = []
    contexts = ("apps", "places", "categories", "devices")
    for ctx, table, maker, small_maker in (
        ("apps", APPS, app_icon, app_icon_small),
        ("places", PLACES_TILE, app_icon, app_icon_small),
        ("places", FOLDERS, folder_icon, folder_icon_small),
        ("categories", CATEGORIES, app_icon, app_icon_small),
        ("devices", DEVICES, app_icon, app_icon_small),
    ):
        large_dir = out / "scalable" / ctx
        small_dir = out / "small" / ctx
        large_dir.mkdir(parents=True, exist_ok=True)
        small_dir.mkdir(parents=True, exist_ok=True)
        for glyph, aliases in table.items():
            svg, small_svg = maker(glyph), small_maker(glyph)
            for alias in aliases:
                (large_dir / f"{alias}.svg").write_text(svg, encoding="utf-8")
                (small_dir / f"{alias}.svg").write_text(small_svg, encoding="utf-8")
                names.append(f"{ctx}/{alias}")
    for sub, size_dir in (("small", "small"), ("scalable", "scalable")):
        sd = out / sub / "status"
        sd.mkdir(parents=True, exist_ok=True)
        for alias, svg in _status_icons().items():
            (sd / f"{alias}.svg").write_text(svg, encoding="utf-8")
            if sub == "small":
                names.append(f"status/{alias}")
    context_names = {"apps": "Applications", "places": "Places", "categories": "Categories", "devices": "Devices"}
    directories = [f"small/{c}" for c in contexts] + [f"scalable/{c}" for c in contexts] + ["small/status", "scalable/status"]
    sections = []
    for c in contexts:
        sections.append(f"[small/{c}]\nContext={context_names[c]}\nSize=22\nMinSize=16\nMaxSize=32\nType=Scalable\n")
    for c in contexts:
        sections.append(f"[scalable/{c}]\nContext={context_names[c]}\nSize=48\nMinSize=33\nMaxSize=512\nType=Scalable\n")
    sections.append("[small/status]\nContext=Status\nSize=22\nMinSize=16\nMaxSize=32\nType=Scalable\n")
    sections.append("[scalable/status]\nContext=Status\nSize=48\nMinSize=33\nMaxSize=512\nType=Scalable\n")
    (out / "index.theme").write_text(
        "[Icon Theme]\nName=ProfOS\nComment=PROF Design System icon theme - 24 px grid, 1.75 px round stroke, accent gradient\n"
        f"Inherits=breeze-dark,hicolor\nDirectories={','.join(directories)}\n"
        "FollowsColorScheme=false\n\n" + "\n".join(sections),
        encoding="utf-8",
    )
    return sorted(names)


# --------------------------------------------------------------------------- plasma theme
def _frame(prefix: str, x0: float, y0: float, radius: float, fill: str, fill_opacity: float,
           edge: tuple[str, float] | None, highlight: tuple[str, float] | None) -> str:
    """Emit Plasma FrameSvg 9-slice elements (<prefix>topleft ... <prefix>bottomright).

    Each slice is self-contained (Qt SVG renders elements by id in isolation and has no clipPath),
    so corners draw their own quarter-arc fill, outer edge line, and inner highlight line.
    """
    R = radius
    S = R + 2          # corner slice size
    M = 4              # stretchable middle slice size
    W = 2 * S + M
    out: list[str] = []

    # Hairlines are *filled* 1px bands, never strokes: Qt SVG adds the half-pen overhang to
    # boundsOnElement(), so a stroked 4px edge slice reports 5px and Plasma's stretched render
    # leaves ~70px gaps next to the corners. Filled bands keep every slice's bounds exact.
    def bands(band_fn) -> str:
        parts = []
        if edge:
            parts.append(f'<path d="{band_fn(0, 1)}" fill="{edge[0]}" fill-opacity="{edge[1]}"/>')
        if highlight:
            parts.append(f'<path d="{band_fn(1, 2)}" fill="{highlight[0]}" fill-opacity="{highlight[1]}"/>')
        return "".join(parts)
    def corner(name: str, bx: float, by: float, dx: int, dy: int) -> None:
        sweep = 1 if dx * dy > 0 else 0
        fill_d = (f"M{bx},{by + dy * S} L{bx},{by + dy * R} A{R},{R} 0 0 {sweep} {bx + dx * R},{by} "
                  f"L{bx + dx * S},{by} L{bx + dx * S},{by + dy * S} Z")
        def band(i0: float, i1: float) -> str:
            r0, r1 = R - i0, R - i1
            return (f"M{bx + dx * i0},{by + dy * S} L{bx + dx * i0},{by + dy * R} "
                    f"A{r0},{r0} 0 0 {sweep} {bx + dx * R},{by + dy * i0} L{bx + dx * S},{by + dy * i0} "
                    f"L{bx + dx * S},{by + dy * i1} L{bx + dx * R},{by + dy * i1} "
                    f"A{r1},{r1} 0 0 {1 - sweep} {bx + dx * i1},{by + dy * R} L{bx + dx * i1},{by + dy * S} Z")
        out.append(f'<g id="{prefix}{name}"><path d="{fill_d}" fill="{fill}" fill-opacity="{fill_opacity}"/>{bands(band)}</g>')
    def hedge(name: str, y_outer: float, dy: int) -> None:
        x, y = x0 + S, (y_outer if dy > 0 else y_outer - S)
        rect = f'<rect x="{x}" y="{y}" width="{M}" height="{S}" fill="{fill}" fill-opacity="{fill_opacity}"/>'
        def band(i0: float, i1: float) -> str:
            ya, yb = sorted((y_outer + dy * i0, y_outer + dy * i1))
            return f"M{x},{ya} L{x + M},{ya} L{x + M},{yb} L{x},{yb} Z"
        out.append(f'<g id="{prefix}{name}">{rect}{bands(band)}</g>')
    def vedge(name: str, x_outer: float, dx: int) -> None:
        x, y = (x_outer if dx > 0 else x_outer - S), y0 + S
        rect = f'<rect x="{x}" y="{y}" width="{S}" height="{M}" fill="{fill}" fill-opacity="{fill_opacity}"/>'
        def band(i0: float, i1: float) -> str:
            xa, xb = sorted((x_outer + dx * i0, x_outer + dx * i1))
            return f"M{xa},{y} L{xb},{y} L{xb},{y + M} L{xa},{y + M} Z"
        out.append(f'<g id="{prefix}{name}">{rect}{bands(band)}</g>')
    corner("topleft", x0, y0, 1, 1)
    corner("topright", x0 + W, y0, -1, 1)
    corner("bottomleft", x0, y0 + W, 1, -1)
    corner("bottomright", x0 + W, y0 + W, -1, -1)
    hedge("top", y0, 1)
    hedge("bottom", y0 + W, -1)
    vedge("left", x0, 1)
    vedge("right", x0 + W, -1)
    out.append(f'<rect id="{prefix}center" x="{x0 + S}" y="{y0 + S}" width="{M}" height="{M}" fill="{fill}" fill-opacity="{fill_opacity}"/>')
    return "".join(out)


def _task_frame(prefix: str, x0: float, y0: float, tile_opacity: float, pill: str | None,
                pill_opacity: float, inset: int) -> str:
    """9-slice task button: rounded tile plus a bottom pill whose length = width - 2*inset.

    The bottom corners are `inset` px wide, so only the stretchable bottom edge carries the
    pill — giving a short centered indicator like the Windows 11 taskbar.
    """
    R, CW, CH, M, PH = 6, inset, 8, 4, 3
    W, H = 2 * CW + M, 2 * CH + M
    white = "#FFFFFF"
    def tile(x, y, w, h):
        return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{white}" fill-opacity="{tile_opacity}"/>'
    def corner_path(cx, cy, dx, dy):
        sweep = 1 if dx * dy > 0 else 0
        return (f'<path d="M{cx},{cy + dy * CH} L{cx},{cy + dy * R} A{R},{R} 0 0 {sweep} {cx + dx * R},{cy} '
                f'L{cx + dx * CW},{cy} L{cx + dx * CW},{cy + dy * CH} Z" fill="{white}" fill-opacity="{tile_opacity}"/>')
    out = []
    out.append(f'<g id="{prefix}topleft">{corner_path(x0, y0, 1, 1)}</g>')
    out.append(f'<g id="{prefix}topright">{corner_path(x0 + W, y0, -1, 1)}</g>')
    out.append(f'<g id="{prefix}bottomleft">{corner_path(x0, y0 + H, 1, -1)}</g>')
    out.append(f'<g id="{prefix}bottomright">{corner_path(x0 + W, y0 + H, -1, -1)}</g>')
    out.append(f'<g id="{prefix}top">{tile(x0 + CW, y0, M, CH)}</g>')
    bottom = tile(x0 + CW, y0 + CH + M, M, CH)
    if pill:
        bottom += (f'<rect x="{x0 + CW}" y="{y0 + H - PH - 2}" width="{M}" height="{PH}" '
                   f'fill="{pill}" fill-opacity="{pill_opacity}"/>')
    out.append(f'<g id="{prefix}bottom">{bottom}</g>')
    out.append(f'<g id="{prefix}left">{tile(x0, y0 + CH, CW, M)}</g>')
    out.append(f'<g id="{prefix}right">{tile(x0 + CW + M, y0 + CH, CW, M)}</g>')
    out.append(f'<g id="{prefix}center">{tile(x0 + CW, y0 + CH, M, M)}</g>')
    return "".join(out)


def _hints(prefix: str, x0: float, y0: float, top: int, bottom: int, left: int, right: int) -> str:
    return (
        f'<rect id="{prefix}hint-top-margin" x="{x0}" y="{y0}" width="4" height="{top}" fill="none"/>'
        f'<rect id="{prefix}hint-bottom-margin" x="{x0 + 6}" y="{y0}" width="4" height="{bottom}" fill="none"/>'
        f'<rect id="{prefix}hint-left-margin" x="{x0 + 12}" y="{y0}" width="{left}" height="4" fill="none"/>'
        f'<rect id="{prefix}hint-right-margin" x="{x0 + 12}" y="{y0 + 6}" width="{right}" height="4" fill="none"/>'
    )


def _svg_doc(width: int, height: int, body: str, prefixes: tuple[str, ...] = ("",)) -> str:
    # Plasma tiles border slices unless hint-stretch-borders exists; tiling thin slices leaves
    # visible seams, so every frame (and every prefix) asks for stretched borders.
    hints = "".join(f'<rect id="{p}hint-stretch-borders" x="{width - 2}" y="{height - 2}" width="1" height="1" fill="none"/>'
                    for p in prefixes)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">'
            f"{body}{hints}</svg>\n")



def _plasma_icon_sheet(icons: dict[str, str]) -> str:
    """One Plasma-theme icon SVG: every name is emitted as 22-22-<name>, 16-16-<name> and <name>
    on a 24 px pitch with an invisible bounds rect (Plasma renders elements by id and bounds)."""
    parts = []
    x = 0
    for name, body in icons.items():
        for pre in ("22-22-", "16-16-", ""):
            parts.append(
                f'<g id="{pre}{name}" transform="translate({x} 0)"><rect width="22" height="22" fill="none"/>'
                f'<g transform="translate(-1 -1) scale(1.0)" fill="none" stroke="{_ST_INK}" stroke-width="1.8" '
                f'stroke-linecap="round" stroke-linejoin="round">{body}</g></g>'
            )
            x += 24
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {x} 22" width="{x}" height="22">' + "".join(parts) + "</svg>\n"
def _plasma_status_sheets() -> dict[str, str]:
    audio = {f"audio-volume-{l}": _volume(l) for l in ("muted", "low", "medium", "high")}
    net: dict[str, str] = {}
    off = '<g opacity="0.55">' + _GLOBE + "</g>" + '<path d="M5 5l14 14"/>'
    for n in ("network-wired", "network-wired-activated", "network-wired-available", "network-wired-activated-limited",
              "network-wired-activated-locked"):
        net[n] = _GLOBE
    for n in ("network-unavailable", "network-wireless-disconnected", "network-wireless-off", "network-flightmode-on",
              "network-mobile-off", "network-wireless-available", "network-wireless-on"):
        net[n] = off if "off" in n or n.endswith("disconnected") or n.endswith("unavailable") else _wifi(3)
    for pct, lv in ((100, 3), (80, 3), (60, 2), (40, 2), (20, 1), (0, 0)):
        for suf in ("", "-locked", "-limited"):
            net[f"network-wireless-{pct}{suf}"] = _wifi(lv)
        net[f"network-wireless-connected-{'00' if pct == 0 else pct}"] = _wifi(lv)
    return {"icons/audio.svg": _plasma_icon_sheet(audio), "icons/network.svg": _plasma_icon_sheet(net)}

def build_plasma_theme(out: Path) -> list[str]:
    """Generate the 'prof-glass' Plasma desktop theme; unlisted SVGs fall back to Breeze ('default')."""
    if out.exists():
        shutil.rmtree(out)
    s, a, st = C["surface"], C["accent"], C["status"]
    black, white = "#000000", "#FFFFFF"
    surface = hex6(s["raised"])
    files: dict[str, str] = {}

    def glass(radius: float, opacity: float, margins: tuple[int, int, int, int]) -> str:
        body = _frame("", 0, 0, radius, surface, opacity, (black, 0.55), (white, 0.09))
        body += _frame("mask-", 100, 0, radius, black, 1.0, None, None)
        body += _hints("", 200, 0, *margins)
        return _svg_doc(260, 100, body, ("", "mask-"))

    # Full-width Windows 11-style taskbar (edges touching the screen are hidden by Plasma),
    # popups (start menu, tray), and tooltips.
    files["widgets/panel-background.svg"] = glass(8, 0.86, (4, 4, 6, 6))
    files["dialogs/background.svg"] = glass(12, 0.95, (12, 12, 12, 12))
    files["widgets/tooltip.svg"] = glass(10, 0.96, (8, 8, 10, 10))

    # Task manager buttons, Windows 11 style: a soft rounded tile on hover/focus and a short
    # pill indicator at the bottom (grey = running, cyan and wider = focused).
    states = [
        # prefix, tile opacity, pill color, pill opacity, pill inset (each side)
        ("hover-", 0.07, None, 0.0, 20),
        ("launcher-hover-", 0.07, None, 0.0, 20),
        ("normal-", 0.0, "#9AA6B8", 0.85, 21),
        ("normal-hover-", 0.07, "#9AA6B8", 0.95, 21),
        ("focus-", 0.10, hex6(a["primary"]), 1.0, 16),
        ("focus-hover-", 0.13, hex6(a["primary"]), 1.0, 16),
        ("minimized-", 0.0, "#6B7587", 0.8, 21),
        ("minimized-hover-", 0.07, "#6B7587", 0.9, 21),
        ("attention-", 0.10, hex6(st["warning"]), 1.0, 16),
        ("attention-hover-", 0.13, hex6(st["warning"]), 1.0, 16),
    ]
    body = ""
    for i, (prefix, tile, pill, pill_op, inset) in enumerate(states):
        body += _task_frame(prefix, 0, i * 60, tile, pill, pill_op, inset)
        body += _hints(prefix, 80, i * 60, 4, 6, 4, 4)
    files["widgets/tasks.svg"] = _svg_doc(120, 60 * len(states), body, ("",) + tuple(st_[0] for st_ in states))
    # List/grid highlights (Kickoff sidebar, favorites, search results).
    body = ""
    for i, (prefix, color, opacity, edge) in enumerate([
        ("hover", white, 0.07, (white, 0.08)),
        ("selected", hex6(a["primary"]), 0.18, (hex6(a["primary"]), 0.45)),
        ("selected+hover", hex6(a["primary"]), 0.26, (hex6(a["primary"]), 0.60)),
    ]):
        body += _frame(f"{prefix}-", 0, i * 40, 8, color, opacity, edge, None)
        body += _hints(f"{prefix}-", 60, i * 40, 4, 4, 6, 6)
    files["widgets/viewitem.svg"] = _svg_doc(100, 120, body, ("", "hover-", "selected-", "selected+hover-"))

    files.update(_plasma_status_sheets())
    for rel, text in files.items():
        path = out / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
    metadata = {
        "KPlugin": {
            "Authors": [{"Name": "PROF OS"}],
            "Category": "",
            "Description": f"PROF Design System {T['version']} - rounded dark glass panels and popups",
            "EnabledByDefault": True,
            "Id": "prof-glass",
            "License": "LGPL",
            "Name": "PROF Glass",
            "Version": T["version"],
        },
        "X-Plasma-API": "5.0",
    }
    (out / "metadata.json").write_text(json.dumps(metadata, indent=4) + "\n", encoding="utf-8")
    return sorted(files)


# --------------------------------------------------------------------------- docs
def build_docs(icon_names: list[str], plasma_files: list[str]) -> str:
    rows = []
    for group, items in C.items():
        for key, value in items.items():
            rows.append(f"| `color.{group}.{key}` | `{value}` |")
    scale = ", ".join(f"{k} {v}px" for k, v in T["type"]["scale"].items())
    space = ", ".join(f"{k}={v}px" for k, v in T["space"].items())
    radius = ", ".join(f"{k}={v}px" for k, v in T["radius"].items())
    motion = ", ".join(f"{k} {v}ms" for k, v in T["motion"].items() if isinstance(v, int))
    return f"""# {T['name']} v{T['version']}

Single source of truth: `design/tokens.json`. Regenerate everything with `python3 design/build-design-system.py` (add `--specimen` to refresh the specimen sheet). The build runs it automatically.

![Design system specimen](design-system-specimen.png)

## Principles

1. **Dark glass, quiet chrome.** Surfaces step up in lightness (`base` -> `raised` -> `overlay` -> `high`); elevation is communicated by lightness and a hairline border, not heavy shadows.
2. **One accent system.** Cyan `#38BDF8` leads, indigo `#6366F1` supports, aqua `#22D3EE` highlights hover. Status colors are reserved for state.
3. **Compact and aligned.** All spacing uses a 4 px base unit; radii are drawn from a short scale.
4. **Consistent icons.** Every icon shares one grid, stroke, and gradient so the set reads as one family.

## Color tokens

| Token | Value |
| --- | --- |
{chr(10).join(rows)}

Contrast: `text.primary` on `surface.base` is about 17:1 and `text.secondary` on `surface.base` is about 7:1 (both WCAG AAA); `text.on-accent` on `accent.primary` is about 9:1.

## Spacing, radius, type, motion

- Spacing: {space}
- Radius: {radius}
- Type: UI `{T['type']['family-ui']}`, mono `{T['type']['family-mono']}`; scale {scale}
- Motion: {motion}; easing `{T['motion']['easing']}`

## Icon system (`ProfOS` theme)

- Canvas 48 px; tile radius {ICON['tile-radius']} px; glyphs drawn on a {ICON['grid']} px grid, {ICON['stroke']} px stroke, round caps and joins.
- Application and place tiles use a vertical `surface.high` -> `surface.base` gradient, a 14% white hairline, and a cyan -> blue -> indigo glyph gradient.
- Folders share one silhouette with an accent rule and a 70% scale emblem (documents, downloads, pictures, music, videos, code).
- The theme inherits `breeze-dark` and `hicolor`, so unthemed icons (status, actions, third-party brands such as Firefox) fall back gracefully. It is selected in `kdeglobals` via `[Icons] Theme=ProfOS`.
- Two size tiers: `small/` (16-32 px, 6 px tile radius, heavier ~1.5 px stroke, folder emblems omitted) for sidebars, menus and lists; `scalable/` (33 px and up) for the dock, launcher grid and file views.
- Contexts: applications, places, menu categories (every Kickoff sidebar category), and devices.
- {len(icon_names)} icon names are provided: {', '.join(f'`{n.split("/")[1]}`' for n in icon_names)}.

## Plasma theme (`PROF Glass`)

- Rounded translucent frames in `surface.raised`: dock and top capsule 16 px radius at 80% opacity; popups 14 px at 94%; tooltips 10 px at 96%.
- Every frame has a 1 px dark outer edge (55% black) for separation from any wallpaper and a 1 px inner hairline (9% white) for a glass highlight; matching `mask-*` elements let KWin blur exactly the frame shape.
- Task buttons are transparent at rest, 7% white on hover, and accent-tinted (16% fill + 55% accent edge) when focused; list highlights use the same accent language.
- Selected through `plasmarc` (`[Theme] name=prof-glass`); any element not provided falls back to Breeze.
- Files: {', '.join(f'`{f}`' for f in plasma_files)}.

## Applying the system

| Output | Generated file |
| --- | --- |
| KDE color scheme | `config/skel/.local/share/color-schemes/ProfGlassDark.colors` |
| Kvantum widget colors | `config/skel/.config/Kvantum/ProfGlassDark/ProfGlassDark.kvconfig` |
| Icon theme | `config/icons/ProfOS/` (installed to `/usr/share/icons/ProfOS`) |
| Plasma theme | `config/plasma/desktoptheme/prof-glass/` (installed to `/usr/share/plasma/desktoptheme/prof-glass`) |
"""


# --------------------------------------------------------------------------- specimen
def build_specimen(icon_root: Path, out_png: Path) -> None:
    from PIL import Image, ImageDraw, ImageFont

    def fnt(size: int, bold: bool = False):
        for p in (
            "/usr/share/fonts/truetype/montserrat/Montserrat-Bold.ttf" if bold else "/usr/share/fonts/truetype/montserrat/Montserrat-Regular.ttf",
            "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf" if bold else "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        ):
            if Path(p).exists():
                return ImageFont.truetype(p, size)
        return ImageFont.load_default()

    def col(h: str):
        h = h.lstrip("#")
        return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))

    W, H = 1600, 1300
    img = Image.new("RGB", (W, H), col(C["surface"]["base"]))
    d = ImageDraw.Draw(img)
    pad = 56
    d.text((pad, 44), "PROF Design System", font=fnt(40, True), fill=col(C["text"]["primary"]))
    d.text((pad, 96), f"v{T['version']}  -  dark glass, one accent system, one icon family", font=fnt(18), fill=col(C["text"]["secondary"]))
    d.rectangle((pad, 140, pad + 120, 143), fill=col(C["accent"]["primary"]))

    # Color swatches
    y = 180
    d.text((pad, y), "COLOR", font=fnt(14, True), fill=col(C["accent"]["primary"]))
    y += 34
    x = pad
    for group in ("surface", "accent", "status"):
        for key, value in C[group].items():
            d.rounded_rectangle((x, y, x + 124, y + 86), radius=12, fill=col(value), outline=col(C["surface"]["high"]))
            lum = sum(col(value)) / 3
            ink = col(C["text"]["on-accent"]) if lum > 140 else col(C["text"]["primary"])
            d.text((x + 12, y + 14), key, font=fnt(14, True), fill=ink)
            d.text((x + 12, y + 56), hex6(value), font=fnt(13), fill=ink)
            x += 134
    y += 130

    # Type scale
    d.text((pad, y), "TYPE", font=fnt(14, True), fill=col(C["accent"]["primary"]))
    y += 30
    for name, size in reversed(list(T["type"]["scale"].items())):
        d.text((pad, y), f"{name.title()}  {size}px", font=fnt(size + 6, name in ("display", "headline", "title")), fill=col(C["text"]["primary"]))
        y += size + 22

    # Radius / spacing (right column)
    rx = 900
    ry = 400
    d.text((rx, ry), "RADIUS", font=fnt(14, True), fill=col(C["accent"]["primary"]))
    xx = rx
    for name, value in T["radius"].items():
        r = min(value, 36)
        d.rounded_rectangle((xx, ry + 30, xx + 72, ry + 102), radius=r, fill=col(C["surface"]["overlay"]), outline=col(C["accent"]["primary"]))
        d.text((xx, ry + 112), f"{name} {value}", font=fnt(13), fill=col(C["text"]["secondary"]))
        xx += 96
    ry += 150
    d.text((rx, ry), "SPACING", font=fnt(14, True), fill=col(C["accent"]["primary"]))
    xx = rx
    for name, value in T["space"].items():
        d.rectangle((xx, ry + 30, xx + value, ry + 30 + value), fill=col(C["accent"]["primary"]))
        d.text((xx, ry + 38 + value + 4), str(value), font=fnt(12), fill=col(C["text"]["secondary"]))
        xx += value + 22

    # Icons
    iy = 790
    d.text((pad, iy), "ICONS", font=fnt(14, True), fill=col(C["accent"]["primary"]))
    iy += 34
    seen, files = set(), []
    for ctx in ("apps", "categories", "devices", "places"):
        for p in sorted((icon_root / "scalable" / ctx).glob("*.svg")):
            if p.read_text(encoding="utf-8") in seen:
                continue
            seen.add(p.read_text(encoding="utf-8"))
            files.append(p)
    size, gap = 72, 30
    x = pad
    with tempfile.TemporaryDirectory() as tmp:
        for p in files:
            png = Path(tmp) / (p.stem + ".png")
            subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size), "-o", str(png), str(p)], check=True)
            tile = Image.open(png).convert("RGBA")
            img.paste(tile, (x, iy), tile)
            label = p.stem.replace("org.kde.", "").replace("applications-", "")[:12]
            d.text((x, iy + size + 6), label, font=fnt(10), fill=col(C["text"]["secondary"]))
            x += size + gap
            if x > W - size - pad:
                x = pad
                iy += size + 40
        # Small tier preview strip (rendered at 22 px, the Kickoff sidebar size).
        iy += size + 56
        d.text((pad, iy), "SMALL TIER  (22 px - sidebars, menus, lists)", font=fnt(14, True), fill=col(C["accent"]["primary"]))
        iy += 30
        x = pad
        small_names = ["applications-development", "applications-internet", "preferences-system", "applications-system",
                       "applications-utilities", "applications-office", "applications-multimedia", "applications-graphics",
                       "applications-games", "applications-science", "applications-education", "applications-other",
                       "applications-all", "user-home", "folder", "computer", "drive-harddisk"]
        for name in small_names:
            hit = next((q for q in (icon_root / "small").glob(f"*/{name}.svg")), None)
            if hit is None:
                continue
            png = Path(tmp) / f"s-{name}.png"
            subprocess.run(["rsvg-convert", "-w", "22", "-h", "22", "-o", str(png), str(hit)], check=True)
            tile = Image.open(png).convert("RGBA")
            img.paste(tile, (x, iy), tile)
            x += 22 + 18
    img.save(out_png, optimize=True)


def main() -> int:
    (ROOT / "config/skel/.local/share/color-schemes").mkdir(parents=True, exist_ok=True)
    (ROOT / "config/skel/.local/share/color-schemes/ProfGlassDark.colors").write_text(build_color_scheme(), encoding="utf-8")
    (ROOT / "config/skel/.config/Kvantum/ProfGlassDark/ProfGlassDark.kvconfig").write_text(build_kvantum(), encoding="utf-8")
    icon_root = ROOT / "config/icons/ProfOS"
    names = build_icon_theme(icon_root)
    plasma_files = build_plasma_theme(ROOT / "config/plasma/desktoptheme/prof-glass")
    (ROOT / "docs").mkdir(exist_ok=True)
    (ROOT / "docs/DESIGN-SYSTEM.md").write_text(build_docs(names, plasma_files), encoding="utf-8")
    if "--specimen" in sys.argv:
        build_specimen(icon_root, ROOT / "docs/design-system-specimen.png")
    print(f"design system: {len(names)} icon names (x2 size tiers), Plasma theme ({len(plasma_files)} SVGs), color scheme, Kvantum colors, docs")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
