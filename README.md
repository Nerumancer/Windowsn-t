# Windowsn't

A Linux system that uses Wine and the ReactOS shell as its whole desktop.
It comes in two sizes: **32-bit** for old machines and **64-bit** for newer ones.
It is built on Arch Linux and Arch Linux 32, so the base system is installed from
binary packages, not compiled.
It is a small tribute to [loss32](https://loss32.org/): cursed, funny, and easy to install on old laptops.

First test release: **0.1**, as bootable ISO files. It is published on [GitHub Releases](https://github.com/Nerumancer/Windowsn-t/releases/tag/v0.1).

## What you see

- The laptop runs Linux.
- The screen shows a Windows-style desktop: taskbar, Start menu, desktop icons, and folder windows.
- The desktop is not a Linux desktop. It is ReactOS `explorer.exe` and `shell32.dll` running on Wine.
- Windows apps open on that same desktop.
- Open a terminal and run `fastfetch`. It shows the Linux kernel. The Linux side is still under everything.
- A small desktop updater, **Windowsn't Update**, sits on the Wine desktop. It checks GitHub Releases and updates the whole system in one click.

## Two targets

| Target | Base | Wine | Windows apps it runs |
| --- | --- | --- | --- |
| 32-bit (`x86`) | Arch Linux 32, i686 | 32-bit Wine 11.23 | 32-bit apps only |
| 64-bit (`amd64`) | Arch Linux, x86_64 | 64-bit Wine 11.23 with 32-bit WoW64 support | 32-bit and 64-bit apps |

Both targets use the same scripts and the same desktop shell. The ReactOS shell files are 32-bit, so the 64-bit target keeps 32-bit Wine support to run them. On `amd64` the rest of the system uses normal 64-bit software, such as a modern browser. A 64-bit CPU can also run the 32-bit target, if you want the extra-cursed setup.

## Hardware goal

The system should install on most x86 PCs. There is no short machine list and no per-machine build.

- **`amd64` build:** generic x86-64 baseline, with SSE2 and no AVX requirement. Runs on any 64-bit x86 machine, such as an older Core 2 or Athlon 64, an i5-6300U, an AMD 3015e, or a newer chip.
- **`x86` build:** i686 with SSE2. Runs on 32-bit machines, such as early Intel Atom netbooks, and also on 64-bit machines.
- No `-march=native` tuning. One bundle per target covers many machines.
- Old machines with 1 to 2 GB RAM and old integrated graphics will run slowly. The system should still boot and work.

## How it fits together

| Layer | Job |
| --- | --- |
| Linux kernel (32-bit or 64-bit x86) | Runs the machine |
| Arch Linux or Arch Linux 32 base (binary packages) | C library and system programs |
| systemd | Boots the system and starts the services |
| Xorg | Draws windows on the screen |
| Wine 11.23 (built from source, with two patches) | Runs Windows programs |
| ReactOS `explorer.exe` + `shell32.dll` | The desktop: taskbar, Start menu, icons, folder windows |
| Windows apps and a Linux terminal | The things you use |

There is no Linux desktop environment. Xorg only draws. Wine's ReactOS shell is the desktop.

## How it ships

The release is a bootable **ISO** per target, not a multi-gigabyte one.

- **Install ISO (`x86` and `amd64`):** one ISO file per target. The `amd64` ISO is 1.7 GB, the `x86` ISO is 1.6 GB, and each system bundle is about 800 MB (Wine is large). It boots from a USB stick or a CD/DVD. The same file works in both cases. It holds the retro graphical installer and the trimmed system bundle, so the install needs no network. The installer shows the CPU model and lists the disks, the user picks a disk, clicks Install, and the rest uses good defaults.
- **Boot support:** the `amd64` ISO boots on BIOS and UEFI machines. The `x86` ISO boots on BIOS machines, which is what early 32-bit hardware uses.
- **System bundle in the release:** the same trimmed system as an archive. The updater desklet uses it.
- **Tiny project repo:** build scripts, package lists, patches, installer source, updater source, and shell glue.

GitHub Actions builds the ISOs with pacman and one Wine compile per target, and publishes them as GitHub Releases. The laptops only download the ISO or copy it to a USB stick. Sizes of the 0.1 builds: `amd64` ISO 1.7 GB, `x86` ISO 1.6 GB, system bundles about 0.8 GB, installed `/usr` about 1.8 GB.

## Trimmed to the bone

The target system never compiles anything, so it does not need a compiler or a package manager. We leave those out, and also:

- compilers, linkers, cross compilers, build tools, headers, and pacman (the Arch package manager)
- documentation, man pages, test suites, static libraries, and debug symbols
- locales other than English, extra fonts, and sample files
- kernel modules and firmware for hardware the system does not use
- graphics drivers beyond common Intel and AMD chips, plus a software-rendering fallback

Binaries are stripped. The goal is a few hundred megabytes, not a gigabyte. That is a big cut, but Wine itself is large, so the first `amd64` build still has about 1.8 GB in `/usr` and a 0.8 GB system bundle.

## Updates from GitHub

The system updates itself from GitHub Releases of this repository.

- **Windowsn't Update** is a small Win32 desklet on the Wine desktop. It looks like an old Windows Update window. It ships already installed on the desktop.
- It checks the latest GitHub release when you click Check for updates.
- When a new version exists, it shows the version. One click starts the update.
- The front end downloads and verifies the new system bundle from the release. A small Linux helper with root rights (`wn-updated.service`) swaps the system files. User files in the home folder stay.
- Updates replace the whole system: Linux base, kernel, Xorg, Wine, the ReactOS shell, and the updater itself. Not only one app.
- The old system stays available as `/usr.prev`, so a bad update can be rolled back with the root command `wn-rollback`.

## Plan

- [x] Switch the build to Arch Linux (`amd64`) and Arch Linux 32 (`x86`) build roots. (Both targets are built.)
- [ ] Prepare a minimal Arch base for both targets with the generic CPU baseline.
- [ ] Trim the system: no compiler, no pacman, no docs, unused drivers removed, binaries stripped.
- [ ] Build Wine 11.23 on each target.
- [ ] Run simple Windows apps: 32-bit apps on both targets, plus 64-bit apps on `amd64`.
- [x] Start ReactOS `explorer.exe` as the session shell instead of a Linux desktop. (Works on the amd64 build: icons, taskbar, Start button and Start menu. Folder windows are not checked yet.)
- [ ] Fix what breaks, one problem at a time.
- [x] Put a terminal and `fastfetch` on the desktop. (The xterm launchers work in the old amd64 test desktop. `fastfetch` itself was not seen running yet.)
- [ ] Write the updater desklet and its root helper. Test the full update path from one test release to the next. (Source written; systemd unit added; update path not tested.)
- [x] Write the graphical installer. (Tested on the amd64 live ISO in QEMU: welcome, disk list, name page, progress, done. It installs to the chosen disk.)
- [x] Build the bootable install ISOs for `amd64` and `x86`, with the installer and the trimmed bundle inside. (GitHub Actions builds both: `.github/workflows/release.yml`.)
- [ ] Test both ISOs in a virtual machine and on real hardware when possible. (Both ISOs in QEMU, BIOS only: live boot, install and first boot of the installed system done. UEFI boot and real hardware not tested.)
- [x] When the system is ready to test, tag release **0.1** and publish the ISOs and system bundles on GitHub Releases. (GitHub Actions builds the files from tag `v0.1` and uploads them to the `v0.1` release.)
- [ ] Optional polish: Start menu entries, icons, retro wallpaper, boot splash.

## Decisions so far

- **Base:** Arch Linux for `amd64` and Arch Linux 32 (`archlinux32.org`) for `x86`. Both are rolling binary distributions with the same pacman tools, so the base needs no compiling. Arch Linux 32 has no plain `wine` package (only `wine-staging`), so Wine is built from source on both targets anyway.
- **Targets:** `x86` (i686 with SSE2) and `amd64` (generic x86-64 baseline). No native CPU tuning.
- **Hardware:** generic builds for broad x86 coverage. No per-machine builds or machine lists.
- **Release format:** bootable ISO, one per target, for USB sticks and CD/DVD. Offline install, with the trimmed system bundle inside the ISO. Release also carries the system bundle archive for the updater.
- **Ease of use:** graphical installer with good defaults. Install in a few clicks. No compiling on the target.
- **Size:** trimmed hard; no compiler, no package manager, no docs on the target. Target: a few hundred megabytes.
- **Installer:** graphical, retro styled, acts like an old Windows Setup. It shows the CPU model and the disks, and uses defaults that match the target.
- **Updates:** `Windowsn't Update`, a Win32 desklet on the Wine desktop, plus a small root helper (`wn-updated.service`). It checks and installs from GitHub Releases, keeps home files, and keeps the old system for rollback.
- **First release:** 0.1, when the system is ready to test. Assets: `x86` ISO, `amd64` ISO, and the system bundles.
- **Display:** Xorg, not Mutter. Mutter is heavy for old hardware.
- **Wine:** Wine 11.23 built from source with two patches (ReactOS shell support). The `x86` target uses 32-bit Wine only. The `amd64` target uses a WoW64 build: 64-bit Unix side, 32-bit and 64-bit Windows programs.
- **Shell:** ReactOS 0.4.16 `explorer.exe` and `shell32.dll` on Wine, 32-bit files on both targets. This is the experimental part. Expect breakage.
- **Init and services:** systemd on both targets (autologin on `tty1`, `wn-updated.service`, `dhcpcd.service`).
- **Linux desktop environment:** none.

## Status

Release **0.1** is built by GitHub Actions (`.github/workflows/release.yml`) and published on GitHub Releases with five assets: `windowsnt-0.1-amd64.iso`, `windowsnt-0.1-x86.iso`, `windowsnt-0.1-amd64-system.tar.zst`, `windowsnt-0.1-x86-system.tar.zst` and `SHA256SUMS`. Tag `v0.1` points at the released source.

What was built and tested (December 2026):

- `amd64` (Arch Linux base): Wine 11.23 is built from source with the two patches (about 55 minutes on the build machine). `build/mk-iso.sh amd64 0.1` makes the system bundle (about 0.8 GB), the live image and the ISO (1.7 GB).
- QEMU (BIOS, virtio disk, 1280x800), `amd64`: the ISO boots to X and starts the Win32 "Windowsn't Setup" wizard under Wine. It asks for the disk, the computer name and the user name, then installs to the disk in about 50 seconds.
- The installed `amd64` system boots with GRUB, logs in as `user` on `tty1`, starts X and the ReactOS desktop. The desktop shows the ReactOS icons (My Computer, My Documents, ...), the terminal launchers, the taskbar with the Start button, and the **Windowsn't Update** desklet window. The Start menu opens (Programs, Documents, Settings, Search, Run..., Log Off, Shut Down).
- `x86` (Arch Linux 32 base): the same steps make the ISO (1.6 GB) and the system bundle. QEMU (BIOS, virtio disk): the ISO boots to the setup wizard and installs to the disk. The installed system boots with GRUB to the ReactOS desktop.
- `wn-updated.service`, `dhcpcd`, the machine ID and the masked first-boot wizard are correct in the installed `amd64` system. The updater desklet shows "Ready".
- Two bugs found by an audit were fixed in the source after the `amd64` test ISO was built: the update helper could not extract asset URLs from the GitHub JSON, and the desklet could not read the progress value. The release files come from the fixed source and were built by CI; they were not boot-tested.

Not done yet:

- No UEFI boot test and no real-hardware test.
- Folder windows of the ReactOS shell and the desktop right-click menu are not checked.
- The full update from one release to the next is not tested. The updater desklet (Check for updates) and the update helper were not run on the release files.
- The Shut Down and Restart entries in the ReactOS Start menu do not stop or restart the Linux system. On the `x86` test, Restart closed the updater window and the desktop stayed up.
- The `amd64` ISO is 1.7 GB and the `x86` ISO is 1.6 GB, not a few hundred megabytes. Most of it is Wine.

What is in this repository:

- Arch Linux / Arch Linux 32 package lists and build scripts for both targets (`build/arch/`, `build/build.sh`, `build/prune.sh`, `build/mk-iso.sh`).
- Two small Wine 11.23 patches and the ReactOS shell setup (`build/patches/`, `system/usr/local/lib/windowsnt/wn-shell-setup`).
- The Win32 installer source (`src/setup/`) and the updater desklet source (`src/updater/`).
- The installer backend, session scripts, update helper and its systemd service (`system/`).
- A QEMU test helper (`build/qtest.py`).
- Build steps for all of the above in `build/README.md`.

## Related projects

- [loss32](https://loss32.org/): the concept this follows. Not affiliated.
- [ReactOS](https://reactos.org/): source of the shell files.
- [Arch Linux](https://archlinux.org/): the base system for `amd64`.
- [Arch Linux 32](https://archlinux32.org/): the base system for `x86`.

## License

GPL-3.0. See [LICENSE](LICENSE).
