# Windowsn't

A Linux system that uses Wine and the ReactOS shell as its whole desktop.
It comes in two sizes: **32-bit** for old machines and **64-bit** for newer ones.
It is built on Gentoo, because why make it easy.
It is a small tribute to [loss32](https://loss32.org/): cursed, funny, and easy to install on old laptops.

First planned test release: **0.1**, as bootable ISO files.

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
| 32-bit (`x86`) | Gentoo x86, i686 profile | 32-bit Wine | 32-bit apps only |
| 64-bit (`amd64`) | Gentoo amd64 | 64-bit Wine with 32-bit support | 32-bit and 64-bit apps |

Both targets use the same base, the same scripts, and the same desktop shell. The ReactOS shell files are 32-bit, so the 64-bit target keeps 32-bit Wine support to run them. On `amd64` the rest of the system can use normal 64-bit software, such as a modern browser. A 64-bit CPU can also run the 32-bit target, if you want the extra-cursed setup.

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
| Gentoo base (x86 or amd64, compiled from source) | C library and small system programs |
| Xorg | Draws windows on the screen |
| Wine (32-bit, or 64-bit with 32-bit support) | Runs Windows programs |
| ReactOS `explorer.exe` + `shell32.dll` | The desktop: taskbar, Start menu, icons, folder windows |
| Windows apps and a Linux terminal | The things you use |

There is no Linux desktop environment. Xorg only draws. Wine's ReactOS shell is the desktop.

## How it ships

The release is a bootable **ISO** per target, not a multi-gigabyte one.

- **Install ISO (`x86` and `amd64`):** one ISO file per target, a few hundred megabytes, not gigabytes. It boots from a USB stick or a CD/DVD. The same file works in both cases. It holds the retro graphical installer and the trimmed system bundle, so the install needs no network. The installer checks that the target fits the CPU, the user picks a disk, clicks Install, and the rest uses good defaults.
- **Boot support:** the `amd64` ISO boots on BIOS and UEFI machines. The `x86` ISO boots on BIOS machines, which is what early 32-bit hardware uses.
- **System bundle in the release:** the same trimmed system as an archive. The updater desklet uses it.
- **Tiny project repo:** Gentoo configs, build scripts, patches, installer source, updater source, and shell glue.

The fast computer compiles everything once and publishes the ISOs and bundles as GitHub Releases. The laptops only download the ISO or copy it to a USB stick. Exact sizes are unknown until the first build.

## Trimmed to the bone

The target system never compiles anything, so it does not need a compiler or a package manager. We leave those out, and also:

- compilers, linkers, build tools, headers, and Portage (the Gentoo package manager)
- documentation, man pages, test suites, static libraries, and debug symbols
- locales other than English, extra fonts, and sample files
- kernel modules and firmware for hardware the system does not use
- graphics drivers beyond common Intel and AMD chips, plus a software-rendering fallback

Binaries are stripped. The goal is a few hundred megabytes, not a gigabyte. That is a big cut, but Wine itself is large, so it will not reach a few megabytes.

## Updates from GitHub

The system updates itself from GitHub Releases of this repository.

- **Windowsn't Update** is a small Win32 desklet on the Wine desktop. It looks like an old Windows Update window. It ships already installed on the desktop.
- It checks the latest GitHub release when clicked, and on a schedule.
- When a new version exists, it shows the version and the release notes. One click starts the update.
- The front end downloads and verifies the new system bundle from the release. A small Linux helper with root rights swaps the system files. User files in the home folder stay.
- Updates replace the whole system: Linux base, kernel, Xorg, Wine, the ReactOS shell, and the updater itself. Not only one app.
- The old system stays available, so a bad update can roll back.

## Plan

- [ ] Set up Gentoo build environments for `x86` and `amd64` on the fast computer.
- [ ] Prepare a minimal Gentoo base for both targets with the generic CPU baseline.
- [ ] Trim the system: no compiler, no package manager, no docs, unused drivers removed, binaries stripped.
- [ ] Build Wine on each target.
- [ ] Run simple Windows apps: 32-bit apps on both targets, plus 64-bit apps on `amd64`.
- [x] Start ReactOS `explorer.exe` as the session shell instead of a Linux desktop. (Tested in the amd64 build container only. The Start menu does not open yet.)
- [ ] Fix what breaks, one problem at a time.
- [x] Put a terminal and `fastfetch` on the desktop. (The xterm launchers work in the amd64 test desktop. `fastfetch` itself was not seen running yet.)
- [ ] Write the updater desklet and its root helper. Test the full update path from one test release to the next.
- [x] Write the graphical installer. (Source written and compiled. Not tested on a live system yet.)
- [ ] Build the bootable install ISOs, one per target, with the installer and the trimmed bundle inside.
- [ ] Test both ISOs in a virtual machine and on real hardware when possible.
- [ ] When the system is ready to test, tag release **0.1** and publish the ISOs and system bundles on GitHub Releases.
- [ ] Optional polish: Start menu entries, icons, retro wallpaper, boot splash.

## Decisions so far

- **Base:** Gentoo. It has official `x86` and `amd64` ports, so one set of tools covers both targets. It is source-based and minimal by design, which fits a desktop built from the ground up. The cost is compile time; build on a faster machine and ship the result.
- **Targets:** `x86` (i686 with SSE2) and `amd64` (generic x86-64 baseline). No native CPU tuning.
- **Hardware:** generic builds for broad x86 coverage. No per-machine builds or machine lists.
- **Release format:** bootable ISO, one per target, for USB sticks and CD/DVD. Offline install, with the trimmed system bundle inside the ISO. Release also carries the system bundle archive for the updater.
- **Ease of use:** graphical installer with good defaults. Install in a few clicks. No compiling on the target.
- **Size:** trimmed hard; no compiler, no package manager, no docs on the target. Target: a few hundred megabytes.
- **Installer:** graphical, retro styled, acts like an old Windows Setup. It checks the target against the CPU and defaults to the matching one.
- **Updates:** `Windowsn't Update`, a Win32 desklet on the Wine desktop, plus a small root helper. It checks and installs from GitHub Releases, keeps home files, and keeps the old system for rollback.
- **First release:** 0.1, when the system is ready to test. Assets: `x86` ISO, `amd64` ISO, and the system bundles.
- **Display:** Xorg, not Mutter. Mutter is heavy for old hardware.
- **Wine:** built from Gentoo's Wine packages (`app-emulation/wine-vanilla` or `app-emulation/wine-staging`). The `x86` target uses 32-bit Wine only. The `amd64` target uses 64-bit Wine with 32-bit support, so it runs 32-bit and 64-bit Windows apps. Gentoo's `wow64` build flag is an option for later.
- **Shell:** ReactOS `explorer.exe` and `shell32.dll` on Wine, 32-bit files on both targets. This is the experimental part. Expect breakage.
- **Linux desktop environment:** none.

## Status

Work in progress. Release 0.1 is not out yet, and no ISO or system bundle exists yet.

What is in this repository now:

- Gentoo build configuration, trimming and ISO scripts for both targets (`build/`).
- Two small Wine patches and the ReactOS shell setup (`build/patches/`, `system/usr/local/lib/windowsnt/wn-shell-setup`).
- The Win32 installer source (`src/setup/`) and the updater desklet source (`src/updater/`).
- The installer backend, session scripts, update helper and its OpenRC service (`system/`).
- A QEMU test helper (`build/qtest.py`).
- Build steps for all of the above in `build/README.md`.

What was tested so far, on the amd64 build environment under a virtual X display (not from a finished ISO):

- Wine 11.23 with the two patches starts ReactOS `explorer.exe` as the desktop. The taskbar, desktop icons, the updater window and the xterm launchers work.
- The desktop right-click menu opens only as an empty black box.
- The Start menu does not open yet. The shell DLLs are not registered for COM yet.
- The x86 target is not built yet. The x86 package build stopped with an error.
- No ISO has been built, installed or booted.

## Related projects

- [loss32](https://loss32.org/): the concept this follows. Not affiliated.
- [ReactOS](https://reactos.org/): source of the shell files.
- [Gentoo Linux](https://www.gentoo.org/): the base system.

## License

GPL-3.0. See [LICENSE](LICENSE).
