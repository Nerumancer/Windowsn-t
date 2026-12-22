# Windowsn't

A Linux system that uses Wine and the ReactOS shell as its whole desktop.
It comes in two sizes: **32-bit** for old machines and **64-bit** for newer ones.
It is built on Gentoo, because why make it easy.
It is a small tribute to [loss32](https://loss32.org/): cursed, funny, and useful on an old laptop.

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

No multi-gigabyte ISO. The project stays small, and the heavy files are downloaded.

- **The project** (Gentoo configs, build scripts, patches, shell glue) is tiny: a few megabytes at most.
- **The boot image** can be small too: a basic Linux plus an installer, tens of megabytes. It boots the laptop, sets up the disk, and downloads the rest. We can also skip the boot image and install from any Linux USB stick or a network boot.
- **The compiled system** is the heavy part: kernel, base, Xorg, Wine, the ReactOS shell, and fonts. Expect hundreds of megabytes, perhaps around 1 GB, and more with a browser. This part cannot be a few megabytes.
- **The installed system** on the laptop is about the same size as the compiled system.

The fast computer compiles everything once and publishes the compiled system for each target. The old laptop only downloads it. The 32-bit and 64-bit systems come from the same configs. Exact sizes are unknown until the first build.

## Plan

- [ ] Get the laptop specs.
- [ ] Pick the first target: `x86` (old laptop) or `amd64`.
- [ ] Set up a build environment for that target on the fast computer: a Gentoo chroot for the target architecture. The old laptop is too slow to compile Wine and Xorg.
- [ ] Prepare a minimal Gentoo base for that target. No desktop.
- [ ] Add Xorg, graphics support, and fonts.
- [ ] Build Wine on that target.
- [ ] Run simple Windows apps: 32-bit apps on both targets, plus 64-bit apps on `amd64`.
- [ ] Start ReactOS `explorer.exe` as the session shell instead of a Linux desktop.
- [ ] Fix what breaks, one problem at a time.
- [ ] Put a terminal and `fastfetch` on the desktop.
- [ ] Publish the compiled system for download, plus a small boot and install image.
- [ ] Copy or download the built system to the laptop and test it there.
- [ ] Build the other target with the same scripts and shell files.
- [ ] Optional polish: Start menu entries, icons, retro wallpaper, boot splash.

## Decisions so far

- **Base:** Gentoo. It has official `x86` and `amd64` ports, so one set of tools covers both targets. It is source-based and minimal by design, which fits a desktop built from the ground up. The cost is compile time; build on a faster machine and copy the result to the old laptop.
- **Targets:** `x86` (32-bit, i686 profile) and `amd64`, with the same desktop and scripts.
- **Shipping:** a tiny project plus a small boot and install image. The compiled system is downloaded or copied. No full-size ISOs per architecture.
- **Display:** Xorg, not Mutter. Mutter is heavy for old hardware.
- **Wine:** built from Gentoo's Wine packages (`app-emulation/wine-vanilla` or `app-emulation/wine-staging`). The `x86` target uses 32-bit Wine only. The `amd64` target uses 64-bit Wine with 32-bit support, so it runs 32-bit and 64-bit Windows apps; Gentoo's `wow64` build flag is an option for later.
- **Shell:** ReactOS `explorer.exe` and `shell32.dll` on Wine, 32-bit files on both targets. This is the experimental part. Expect breakage.
- **Linux desktop environment:** none.

## Open questions

- Laptop model and specs: CPU, RAM, disk, graphics chip.
- Which target comes first? `x86` for the old laptop is the natural start.
- Does the laptop CPU support SSE2? Many 32-bit Wine builds assume a 686-class CPU with SSE2 (Pentium 4 class or newer).
- Does the laptop boot from USB, or only from CD? Does it have network access during install?
- What does it run now?
- Which Windows apps do you want to run?
- Is the laptop CPU 32-bit only, or is it a 64-bit CPU that can run either target?

## Status

Planning only. Nothing is built or tested yet.

## Related projects

- [loss32](https://loss32.org/): the concept this follows. Not affiliated.
- [ReactOS](https://reactos.org/): source of the shell files.
- [Gentoo Linux](https://www.gentoo.org/): the base system.

## License

GPL-3.0. See [LICENSE](LICENSE).
