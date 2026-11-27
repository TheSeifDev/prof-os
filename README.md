# PROF OS v2

PROF OS is an Ubuntu-minimal-based, Wayland-first engineering workstation with a dark glass desktop, snapd blocking, native APT Firefox and VS Code, Docker/Podman, and opt-in Distrobox security subsystems. It targets amd64 PCs and produces a hybrid BIOS/UEFI live ISO with the Calamares installer.

## Build

Build on Ubuntu with root/sudo, working `mount` and `chroot`, and at least 15 GiB free disk space. The builder chooses Ubuntu 26.04 `resolute` when both the local debootstrap script and official mirror metadata are available; otherwise it falls back automatically to Ubuntu 24.04 `noble` and records that choice in `out/BUILD_MANIFEST.json`.

Install build dependencies on Ubuntu:

```bash
sudo apt-get update
sudo apt-get install -y debootstrap squashfs-tools xorriso grub-pc-bin \
  grub-efi-amd64-bin mtools dosfstools python3-pil python3-yaml shellcheck curl
```

From the repository root, build and validate:

```bash
sudo ./build.sh
./verify.sh
```

If a transient network failure interrupts package installation, retain `.build/rootfs` and resume with `sudo env PROF_RESUME=1 ./build.sh`. Resume mode verifies that the retained chroot matches the selected Ubuntu base and preserves its downloaded APT cache. If customization has already completed and only ISO assembly was interrupted, use `sudo env PROF_RESUME=1 PROF_SKIP_CHROOT=1 ./build.sh`; this mode checks the existing filesystem metadata and required installed packages before skipping customization.

Normal clean builds are noninteractive and remove only the owned `.build/rootfs` and `.build/iso-root` work trees. Resume mode preserves the retained root filesystem. Both modes write:

- `out/prof-os-v2-amd64.iso`
- `out/prof-os-v2-amd64.iso.sha256`
- `out/BUILD_MANIFEST.json`

Optional environment variables: `PROF_BUILD_DIR` changes the disposable build-work directory; `PROF_OUT_DIR` changes the output directory; `PROF_UBUNTU_MIRROR` selects a compatible Ubuntu archive mirror; and `PROF_SQUASH_LEVEL` selects the Zstandard compression level from 1 to 22 (default 10). The builder clears stale chroot bind mounts before resume, removes build-only APT downloads and temporary files, and unmounts pseudo-filesystems before packaging. It checks that the single SquashFS file fits xorriso's ISO file-size limit and reports a clear error if it does not. Keep the build directory on a filesystem with ample free space.

## Validation

`./verify.sh` checks Bash syntax, ShellCheck warnings when ShellCheck is installed, Python and JSON syntax, GitHub Actions and Calamares YAML, SVG XML, and generated PNG dimensions. If the ISO exists, it also verifies the checksum and inspects the `/casper` payload for `filesystem.squashfs`, `vmlinuz`, and `initrd`. When QEMU is installed, a serial-console boot-progress check waits up to 360 seconds for the live login prompt; QEMU is otherwise reported as skipped.

The ISO builder requires privileged bind mounts and chroot. If an environment prohibits them, run static validation and package the Git-ready source tree instead:

```bash
./verify.sh
cd .. && tar --exclude='prof-os/.git' --exclude='prof-os/.build' \
  --exclude='prof-os/.build.log' --exclude='prof-os/wget-log*' \
  --exclude='prof-os/out/*.iso' \
  --exclude='prof-os/out/*.iso.sha256' --exclude='prof-os/out/BUILD_MANIFEST.json' \
  --transform='s,^prof-os,prof-os-v2,' -czf prof-os-v2-builder.tar.gz prof-os
```

The repository workflow can also build and validate the ISO in GitHub Actions using **Actions → Build PROF OS v2 ISO → Run workflow**. Tag pushes matching `v*` trigger the same build. The `.iso` is always uploaded as a workflow artifact; on tags, it is also attached to a GitHub Release when its size is below GitHub's per-release-asset limit.

## Live session and installation

The ISO live account is `prof` with password `prof` and passwordless sudo for the live session only. Do not use those credentials for a persistent installation. The Calamares post-install hook removes the live account and sudoers exception, removes live-only packages/configuration, regenerates initramfs, and updates GRUB. Create a new user in Calamares for an installed system.

The first login starts Plasma Wayland. Firefox launchers select the Dev, Pentest (manual proxy at `127.0.0.1:8080`), and Hardened profiles. The Kali, BlackArch, and Blue Team environments are separate Distrobox containers and consume resources only when started. Use `prof-hub` for optional stacks and `prof-mode {dev|ai|red|blue|lite|status}` for system modes.

## Test, write, and boot

QEMU smoke test (also run by `verify.sh` when available):

```bash
qemu-system-x86_64 -m 4096 -cdrom out/prof-os-v2-amd64.iso -boot d
```

To write the ISO to USB, identify the whole removable device carefully first (`lsblk -p`). The following operation overwrites the selected device; replace `/dev/sdX` with the correct whole-device path, never a partition such as `/dev/sdX1`:

```bash
sudo dd if=out/prof-os-v2-amd64.iso of=/dev/sdX bs=4M status=progress oflag=sync
```

Alternatively, copy the ISO onto a Ventoy USB. Verify the checksum before use:

```bash
(cd out && sha256sum -c prof-os-v2-amd64.iso.sha256)
```

## Design and safety notes

### Design system

PROF OS ships a token-driven design system. `design/tokens.json` is the single source of truth for color, spacing, radius, type, motion, and icon geometry; `design/build-design-system.py` generates the KDE color scheme, Kvantum colors, the custom **ProfOS icon theme** (`config/icons/ProfOS`, installed to `/usr/share/icons/ProfOS` and selected in `kdeglobals`; applications, places, every menu category, and devices, each in a 16–32 px small tier and a 33 px+ scalable tier), the **PROF Glass** Plasma theme (`config/plasma/desktoptheme/prof-glass`, selected in `plasmarc`; rounded translucent dock, top capsule, popups, tooltips, task-button states, and list highlights), and `docs/DESIGN-SYSTEM.md`. The builder runs it automatically, and `verify.sh` checks WCAG contrast, icon and Plasma theme completeness (including every 9-slice frame element), and that generated files match the tokens. See [docs/DESIGN-SYSTEM.md](docs/DESIGN-SYSTEM.md).

### Desktop layout

The first-run Plasma layout uses a centered floating command rail with a fixed width of 58% of the display (clamped to 560–780 px), a 60 px panel height, and an 18 px inset from the bottom edge. This lifts the launcher and its Kickoff popup away from the screen edge, giving the sidebar breathing room. The left action cluster holds the PROF OS launcher and pager, the center is reserved for active tasks, and the right cluster contains system status and show-desktop controls. A 260–360 px top clock capsule uses a 54 px panel, inset 12 px below the top edge, and a compact two-line layout: the time above a short weekday/date line. Floating-panel preferences are seeded in `plasmashellrc`, and an idempotent build-time patch applies the edge insets to Plasma 5.27's native panel view. Both files are refreshed on resumed builds so the custom layout is active in the live session.

The build generates source-controlled wallpaper, logo, and installer banner assets with Pillow, using the preserved original mark at `assets/source/prof-os-logo-original.png` for the app icon, wallpaper, and Calamares branding. APT pins snapd and rejects Ubuntu's Firefox transitional package in favor of Mozilla's signed APT repository. The hardware udev rules implement the requested non-root USB access policy. Mode changes that may interrupt networking require the explicit `--spoof-mac` option and an interactive confirmation. Resetting a Distrobox environment requires typing the exact container name. Security tooling runs in isolated containers rather than replacing host development libraries.

A Noble fallback necessarily supplies the Plasma version packaged by Ubuntu 24.04; Plasma 6 is provided when the selected `resolute` repositories offer it. Hardware, display drivers, package availability, network speed, and optional accelerator support affect runtime behavior and idle memory.
