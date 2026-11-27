# PROF Design System v1.0.0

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
| `color.surface.base` | `#0B0E14` |
| `color.surface.raised` | `#12161F` |
| `color.surface.overlay` | `#181E2A` |
| `color.surface.high` | `#212A3A` |
| `color.text.primary` | `#F1F5F9` |
| `color.text.secondary` | `#94A3B8` |
| `color.text.disabled` | `#64748B` |
| `color.text.on-accent` | `#0B0E14` |
| `color.accent.primary` | `#38BDF8` |
| `color.accent.secondary` | `#6366F1` |
| `color.accent.tertiary` | `#22D3EE` |
| `color.status.success` | `#34D399` |
| `color.status.warning` | `#FBBF24` |
| `color.status.danger` | `#F87171` |
| `color.status.info` | `#38BDF8` |
| `color.border.subtle` | `#FFFFFF14` |
| `color.border.strong` | `#FFFFFF29` |

Contrast: `text.primary` on `surface.base` is about 17:1 and `text.secondary` on `surface.base` is about 7:1 (both WCAG AAA); `text.on-accent` on `accent.primary` is about 9:1.

## Spacing, radius, type, motion

- Spacing: 1=4px, 2=8px, 3=12px, 4=16px, 5=24px, 6=32px, 7=48px
- Radius: sm=6px, md=10px, lg=14px, pill=999px
- Type: UI `Montserrat`, mono `JetBrainsMono Nerd Font`; scale caption 11px, body 13px, title 16px, headline 22px, display 32px
- Motion: fast 120ms, normal 200ms, slow 320ms; easing `cubic-bezier(0.2, 0, 0, 1)`

## Icon system (`ProfOS` theme)

- Canvas 48 px; tile radius 11 px; glyphs drawn on a 24 px grid, 1.75 px stroke, round caps and joins.
- Application and place tiles use a vertical `surface.high` -> `surface.base` gradient, a 14% white hairline, and a cyan -> blue -> indigo glyph gradient.
- Folders share one silhouette with an accent rule and a 70% scale emblem (documents, downloads, pictures, music, videos, code).
- The theme inherits `breeze-dark` and `hicolor`, so unthemed icons (status, actions, third-party brands such as Firefox) fall back gracefully. It is selected in `kdeglobals` via `[Icons] Theme=ProfOS`.
- Two size tiers: `small/` (16-32 px, 6 px tile radius, heavier ~1.5 px stroke, folder emblems omitted) for sidebars, menus and lists; `scalable/` (33 px and up) for the dock, launcher grid and file views.
- Contexts: applications, places, menu categories (every Kickoff sidebar category), and devices.
- 145 icon names are provided: `accessories-text-editor`, `applications-all`, `code`, `com.visualstudio.code`, `docker`, `docker-desktop`, `dolphin`, `kate`, `kitty`, `konsole`, `ksysguard`, `office-calendar`, `org.kde.discover`, `org.kde.dolphin`, `org.kde.kate`, `org.kde.konsole`, `org.kde.korganizer`, `org.kde.plasma-systemmonitor`, `org.kde.systemsettings`, `plasmadiscover`, `podman`, `preferences-system`, `prof-hub`, `system-file-manager`, `system-software-install`, `systemsettings`, `terminal`, `text-editor`, `utilities-system-monitor`, `utilities-terminal`, `visual-studio-code`, `vscode`, `web-browser`, `applications-accessories`, `applications-development`, `applications-development-translation`, `applications-development-web`, `applications-education`, `applications-education-language`, `applications-education-mathematics`, `applications-education-miscellaneous`, `applications-games`, `applications-games-arcade`, `applications-games-board`, `applications-games-card`, `applications-games-children`, `applications-games-logic`, `applications-games-strategy`, `applications-graphics`, `applications-internet`, `applications-multimedia`, `applications-network`, `applications-office`, `applications-other`, `applications-science`, `applications-system`, `applications-toys`, `applications-utilities`, `preferences-desktop-accessibility`, `preferences-desktop-peripherals`, `computer`, `drive-harddisk`, `drive-harddisk-root`, `drive-removable-media`, `drive-removable-media-usb`, `media-removable`, `network-server`, `network-workgroup`, `video-display`, `folder`, `folder-code`, `folder-development`, `folder-documents`, `folder-download`, `folder-music`, `folder-pictures`, `folder-videos`, `user-desktop`, `user-home`, `user-trash`, `audio-volume-high`, `audio-volume-high-panel`, `audio-volume-high-symbolic`, `audio-volume-low`, `audio-volume-low-panel`, `audio-volume-low-symbolic`, `audio-volume-medium`, `audio-volume-medium-panel`, `audio-volume-medium-symbolic`, `audio-volume-muted`, `audio-volume-muted-panel`, `audio-volume-muted-symbolic`, `network-connect`, `network-disconnect`, `network-error`, `network-idle`, `network-offline`, `network-offline-symbolic`, `network-transmit-receive`, `network-unavailable`, `network-wired`, `network-wired-activated`, `network-wired-activated-symbolic`, `network-wired-disconnected`, `network-wired-disconnected-symbolic`, `network-wired-symbolic`, `network-wired-unavailable`, `network-wireless`, `network-wireless-0`, `network-wireless-0-symbolic`, `network-wireless-100`, `network-wireless-100-symbolic`, `network-wireless-20`, `network-wireless-20-symbolic`, `network-wireless-40`, `network-wireless-40-symbolic`, `network-wireless-60`, `network-wireless-60-symbolic`, `network-wireless-80`, `network-wireless-80-symbolic`, `network-wireless-activated`, `network-wireless-connected`, `network-wireless-connected-0`, `network-wireless-connected-100`, `network-wireless-connected-20`, `network-wireless-connected-40`, `network-wireless-connected-60`, `network-wireless-connected-80`, `network-wireless-disconnected`, `network-wireless-offline`, `network-wireless-signal-excellent`, `network-wireless-signal-excellent-secure`, `network-wireless-signal-excellent-symbolic`, `network-wireless-signal-good`, `network-wireless-signal-good-secure`, `network-wireless-signal-good-symbolic`, `network-wireless-signal-none`, `network-wireless-signal-none-secure`, `network-wireless-signal-none-symbolic`, `network-wireless-signal-ok`, `network-wireless-signal-ok-secure`, `network-wireless-signal-ok-symbolic`, `network-wireless-signal-weak`, `network-wireless-signal-weak-secure`, `network-wireless-signal-weak-symbolic`.

## Plasma theme (`PROF Glass`)

- Rounded translucent frames in `surface.raised`: dock and top capsule 16 px radius at 80% opacity; popups 14 px at 94%; tooltips 10 px at 96%.
- Every frame has a 1 px dark outer edge (55% black) for separation from any wallpaper and a 1 px inner hairline (9% white) for a glass highlight; matching `mask-*` elements let KWin blur exactly the frame shape.
- Task buttons are transparent at rest, 7% white on hover, and accent-tinted (16% fill + 55% accent edge) when focused; list highlights use the same accent language.
- Selected through `plasmarc` (`[Theme] name=prof-glass`); any element not provided falls back to Breeze.
- Files: `dialogs/background.svg`, `icons/audio.svg`, `icons/network.svg`, `widgets/panel-background.svg`, `widgets/tasks.svg`, `widgets/tooltip.svg`, `widgets/viewitem.svg`.

## Applying the system

| Output | Generated file |
| --- | --- |
| KDE color scheme | `config/skel/.local/share/color-schemes/ProfGlassDark.colors` |
| Kvantum widget colors | `config/skel/.config/Kvantum/ProfGlassDark/ProfGlassDark.kvconfig` |
| Icon theme | `config/icons/ProfOS/` (installed to `/usr/share/icons/ProfOS`) |
| Plasma theme | `config/plasma/desktoptheme/prof-glass/` (installed to `/usr/share/plasma/desktoptheme/prof-glass`) |
