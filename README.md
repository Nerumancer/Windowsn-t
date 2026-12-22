# Windowsn't

A Linux system that uses Wine and the ReactOS shell as its whole desktop.
It comes in two sizes: **32-bit** for old machines and **64-bit** for newer ones.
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
| 32-bit (`i386`) | Debian 12 i386 | 32-bit Wine | 32-bit apps only |
| 64-bit (`amd64`) | Debian 12 amd64 | 64-bit Wine with 32-bit support | 32-bit and 64-bit apps |

Both targets use the same base, the same scripts, and the same desktop shell. The ReactOS shell files are 32-bit, so the 64-bit target keeps 32-bit Wine support to run them. A 64-bit CPU can also run the 32-bit target, if you want the extra-cursed setup.

## How it fits together

| Layer | Job |
| --- | --- |
| Linux kernel (32-bit or 64-bit x86) | Runs the machine |
| Debian 12 base (i386 or amd64) | C library and small system programs |
| Xorg | Draws windows on the screen |
| Wine (32-bit, or 64-bit with 32-bit support) | Runs Windows programs |
| ReactOS `explorer.exe` + `shell32.dll` | The desktop: taskbar, Start menu, icons, folder windows |
| Windows apps and a Linux terminal | The things you use |

There is no Linux desktop environment. Xorg only draws. Wine's ReactOS shell is the desktop.

## Plan

- [ ] Get the laptop specs.
- [ ] Pick the first target: `i386` (old laptop) or `amd64`.
- [ ] Install a minimal Debian 12 base for that target. No desktop.
- [ ] Add Xorg, graphics support, and fonts.
- [ ] Get Wine working on that target.
- [ ] Run simple Windows apps: 32-bit apps on both targets, plus 64-bit apps on `amd64`.
- [ ] Start ReactOS `explorer.exe` as the session shell instead of a Linux desktop.
- [ ] Fix what breaks, one problem at a time.
- [ ] Put a terminal and `fastfetch` on the desktop.
- [ ] Test on the real laptop.
- [ ] Build the other target with the same scripts and shell files.
- [ ] Optional polish: Start menu entries, icons, retro wallpaper, boot splash.

## Decisions so far

- **Base:** Debian 12 (bookworm). It is the last Debian with a full 32-bit installer, it still has a full 64-bit release, and WineHQ ships packages for both. One base covers both targets.
- **Targets:** `i386` and `amd64`, with the same desktop and scripts.
- **Display:** Xorg, not Mutter. Mutter is heavy for old hardware.
- **Wine:** `i386` uses 32-bit Wine only. `amd64` uses 64-bit Wine with 32-bit support, so it runs 32-bit and 64-bit Windows apps. WoW64-only mode (one 64-bit Wine that runs 32-bit apps without 32-bit libraries) is an option for later.
- **Shell:** ReactOS `explorer.exe` and `shell32.dll` on Wine, 32-bit files on both targets. This is the experimental part. Expect breakage.
- **Linux desktop environment:** none.

## Open questions

- Laptop model and specs: CPU, RAM, disk, graphics chip.
- Which target comes first? `i386` for the old laptop is the natural start.
- Does the laptop boot from USB, or only from CD?
- What does it run now?
- Which Windows apps do you want to run?
- Is the laptop CPU 32-bit only, or is it a 64-bit CPU that can run either target?

## Status

Planning only. Nothing is built or tested yet.

## Related projects

- [loss32](https://loss32.org/): the concept this follows. Not affiliated.
- [ReactOS](https://reactos.org/): source of the shell files.

## License

GPL-3.0. See [LICENSE](LICENSE).
