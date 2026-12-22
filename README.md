# Windowsn't

A 32-bit Linux system that uses Wine and the ReactOS shell as its whole desktop.
It is a small tribute to [loss32](https://loss32.org/): cursed, funny, and useful on an old laptop.

> Boredom at its finest.

## What you see

- The laptop runs Linux.
- The screen shows a Windows-style desktop: taskbar, Start menu, desktop icons, and folder windows.
- The desktop is not a Linux desktop. It is ReactOS `explorer.exe` and `shell32.dll` running on Wine.
- Windows apps open on that same desktop.
- Open a terminal and run `fastfetch`. It shows the Linux kernel. The Linux side is still under everything.

## How it fits together

| Layer | Job |
| --- | --- |
| Linux kernel (32-bit x86) | Runs the machine |
| Debian 12 i386 base | C library and small system programs |
| Xorg | Draws windows on the screen |
| 32-bit Wine | Runs Windows programs |
| ReactOS `explorer.exe` + `shell32.dll` | The desktop: taskbar, Start menu, icons, folder windows |
| Windows apps and a Linux terminal | The things you use |

There is no Linux desktop environment. Xorg only draws. Wine's ReactOS shell is the desktop.

## Plan

- [ ] Get the laptop specs.
- [ ] Install a minimal Debian 12 i386 base. No desktop.
- [ ] Add Xorg, graphics support, and fonts.
- [ ] Get 32-bit Wine to run simple Windows apps.
- [ ] Start ReactOS `explorer.exe` as the session shell instead of a Linux desktop.
- [ ] Fix what breaks, one problem at a time.
- [ ] Put a terminal and `fastfetch` on the desktop.
- [ ] Test on the real laptop.
- [ ] Optional polish: Start menu entries, icons, retro wallpaper, boot splash.

## Decisions so far

- **Base:** Debian 12 i386. It is the last Debian with a full 32-bit installer, and WineHQ has i386 packages for it.
- **Display:** Xorg, not Mutter. Mutter is heavy for old hardware.
- **Wine:** old-style 32-bit build. WoW64 is for 64-bit hosts running 32-bit apps, so it is not the right mode here.
- **Shell:** ReactOS `explorer.exe` and `shell32.dll` on Wine. This is the experimental part. Expect breakage.
- **Linux desktop environment:** none.

## Open questions

- Laptop model and specs: CPU, RAM, disk, graphics chip.
- Does it boot from USB, or only from CD?
- What does it run now?
- Which Windows apps do you want to run?
- Is the CPU 32-bit only, or is it a 64-bit CPU running a 32-bit system?

## Status

Planning only. Nothing is built or tested yet.

## Related projects

- [loss32](https://loss32.org/): the concept this follows. Not affiliated.
- [ReactOS](https://reactos.org/): source of the shell files.

## License

GPL-3.0. See [LICENSE](LICENSE).
