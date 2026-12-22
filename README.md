# Windowsn't

A Linux system that uses Wine and the ReactOS shell as its whole desktop.
It comes in two sizes: **32-bit** for old machines and **64-bit** for newer ones.
It is built on Gentoo, because why make it easy.
It is a small tribute to [loss32](https://loss32.org/): cursed, funny, and useful on old laptops.

> Boredom at its finest.

## What you see

- The laptop runs Linux.
- The screen shows a Windows-style desktop: taskbar, Start menu, desktop icons, and folder windows.
- The desktop is not a Linux desktop. It is ReactOS `explorer.exe` and `shell32.dll` running on Wine.
- Windows apps open on that same desktop.
- Open a terminal and run `fastfetch`. It shows the Linux kernel. The Linux side is still under everything.

## Two targets

| Target | Base | Wine | Windows apps it runs |
| --- | --- | --- | --- |
| 32-bit (`x86`) | Gentoo x86, i686 profile | 32-bit Wine | 32-bit apps only |
| 64-bit (`amd64`) | Gentoo amd64 | 64-bit Wine with 32-bit support | 32-bit and 64-bit apps |

Both targets use the same base, the same scripts, and the same desktop shell. The ReactOS shell files are 32-bit, so the 64-bit target keeps 32-bit Wine support to run them. On `amd64` the rest of the system can use normal 64-bit software, such as a modern browser. A 64-bit CPU can also run the 32-bit target, if you want the extra-cursed setup.

## Machines it should run on

| Machine | CPU facts | Bitness | Target |
| --- | --- | --- | --- |
| Intel Core i5-6300U | Skylake, 2 cores / 4 threads, 15 W, 2015. Intel HD Graphics 520. Up to 32 GB RAM. | 64-bit | `amd64`, or `x86` for the curse |
| AMD 3015e | Zen, 2 cores / 4 threads, 6 W, 2020. Radeon Vega 3 graphics. Single-channel RAM. | 64-bit | `amd64`, or `x86` for the curse |
| Intel Atom | Depends on the model. Early ones (for example N270) are 32-bit only. Later ones (N2600 and newer) are 64-bit. Often 1 to 2 GB RAM. | Both | `x86` if the CPU is 32-bit only, `amd64` if it is 64-bit |

To cover several machines with one bundle, build for the generic CPU baseline, not for the build machine:

- `amd64`: generic x86-64, with SSE2 and no AVX requirement. One bundle runs on the i5-6300U, the 3015e, and any other 64-bit x86 machine. Gentoo's default amd64 binary packages use this baseline.
- `x86`: i686 with SSE2. All three families have SSE2.

Old Atom netbooks are the hard case. The 32-bit target should boot, but Xorg plus Wine on 1 GB RAM and an old integrated GPU will be slow. We need the exact Atom model and RAM size.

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

No multi-gigabyte ISO. The project stays small, and the heavy files are trimmed and then downloaded or copied.

- **Small live installer image.** Tens of megabytes, not gigabytes. One per architecture is fine. It boots to a graphical installer styled like an old Windows Setup. The installer checks the CPU and offers the targets that fit: a 32-bit Atom gets `x86` only; the i5-6300U and the 3015e can pick `amd64` or `x86`. The installer sets up the disk, copies or downloads the trimmed system, installs the boot loader, and asks for a host name and user name. No compiling.
- **Trimmed system bundle.** Kernel, base, Xorg, Wine, the ReactOS shell, fonts, and only the drivers these machines need. Target: a few hundred megabytes.
- **Tiny project repo.** Gentoo configs, build scripts, patches, installer source, and shell glue.

The fast computer compiles everything once and publishes the trimmed bundles and the installer image. The laptops only download or copy. Exact sizes are unknown until the first build.

## Trimmed to the bone

The target system never compiles anything, so it does not need a compiler or a package manager. We leave those out, and also:

- compilers, linkers, build tools, headers, and Portage (the Gentoo package manager)
- documentation, man pages, test suites, static libraries, and debug symbols
- locales other than English, extra fonts, and sample files
- kernel modules and firmware for hardware none of the machines have
- graphics drivers beyond what these machines need, plus a software-rendering fallback

We keep the Intel and AMD graphics support, because the machines use both. Binaries are stripped. The goal is a few hundred megabytes, not a gigabyte. That is a big cut, but Wine itself is large, so it will not reach a few megabytes.

## Plan

- [ ] Get specs for every machine: model, CPU (especially the Atom), RAM, disk, graphics, network, and boot mode (BIOS or UEFI).
- [ ] Set up a Gentoo build environment for each target on the fast computer. The old laptops are too slow to compile Wine and Xorg.
- [ ] Prepare a minimal Gentoo base for `x86` and `amd64`, with the generic CPU baseline.
- [ ] Trim the system: no compiler, no package manager, no docs, unused drivers removed, binaries stripped.
- [ ] Build Wine on each target.
- [ ] Run simple Windows apps: 32-bit apps on both targets, plus 64-bit apps on `amd64`.
- [ ] Start ReactOS `explorer.exe` as the session shell instead of a Linux desktop.
- [ ] Fix what breaks, one problem at a time.
- [ ] Put a terminal and `fastfetch` on the desktop.
- [ ] Write the graphical installer and build the small live image.
- [ ] Publish the trimmed bundles and the installer image.
- [ ] Test on the real machines.
- [ ] Optional polish: Start menu entries, icons, retro wallpaper, boot splash.

## Decisions so far

- **Base:** Gentoo. It has official `x86` and `amd64` ports, so one set of tools covers both targets. It is source-based and minimal by design, which fits a desktop built from the ground up. The cost is compile time; build on a faster machine and ship the result.
- **Targets:** `x86` (i686 with SSE2) and `amd64` (generic x86-64 baseline). No `-march=native` tuning, so one bundle runs on many machines.
- **Machines:** i5-6300U, AMD 3015e, and Intel Atom (exact model still open).
- **Size:** trimmed hard; no compiler, no package manager, no docs on the target. Target: a few hundred megabytes.
- **Shipping:** one small live installer image per architecture and trimmed prebuilt system bundles. No multi-gigabyte ISOs.
- **Installer:** graphical, retro styled, acts like an old Windows Setup. It offers `x86` or `amd64` based on the CPU, then copies or downloads the chosen bundle.
- **Display:** Xorg, not Mutter. Mutter is heavy for old hardware.
- **Wine:** built from Gentoo's Wine packages (`app-emulation/wine-vanilla` or `app-emulation/wine-staging`). The `x86` target uses 32-bit Wine only. The `amd64` target uses 64-bit Wine with 32-bit support, so it runs 32-bit and 64-bit Windows apps. Gentoo's `wow64` build flag is an option for later.
- **Shell:** ReactOS `explorer.exe` and `shell32.dll` on Wine, 32-bit files on both targets. This is the experimental part. Expect breakage.
- **Linux desktop environment:** none.

## Open questions

- Exact machines: model, CPU (especially which Atom), RAM, disk size, graphics, Wi-Fi chip, and boot mode (BIOS or UEFI).
- On the 64-bit machines: use `amd64` for nicer software, or `x86` for maximum curse?
- Which Windows apps do you want to run?
- Do the machines have network access during install? If not, the bundles must fit on a USB stick.
- For the Atom netbook: how much RAM does it have? 1 GB is very tight for Xorg plus Wine.

## Status

Planning only. Nothing is built or tested yet.

## Related projects

- [loss32](https://loss32.org/): the concept this follows. Not affiliated.
- [ReactOS](https://reactos.org/): source of the shell files.
- [Gentoo Linux](https://www.gentoo.org/): the base system.

## License

GPL-3.0. See [LICENSE](LICENSE).
