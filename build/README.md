# Building Windowsn't 0.1

These are the manual steps used to prepare a build root for one target.
Run them as root in a rootful Podman container on a fast amd64 host.
There is no one-command build script yet.

## 1. Base system

1. Import a Gentoo stage3 (openrc) root for the target (`amd64` or `x86`)
   as the container root file system.
2. Copy the Portage files from `build/portage/` into `/etc/portage/`:
   - `make.conf.amd64` -> `/etc/portage/make.conf` (amd64), or
   - `make.conf.x86` -> `/etc/portage/make.conf` (x86)
   - `package.use.common` -> `/etc/portage/package.use/windowsnt`
   - `package.accept_keywords` -> `/etc/portage/package.accept_keywords/windowsnt`
3. Emerge the packages listed in `build/packages.txt`.

## 2. Wine patches

Copy both patches into `/etc/portage/patches/app-emulation/wine-vanilla/`
BEFORE emerging `app-emulation/wine-vanilla`:

- `build/patches/wine-11.23-ros-explorer-known-dlls.patch`
- `build/patches/wine-11.23-ros-explorer-no-wine-shell.patch`

They apply to Wine 11.23. The first lets `ros-explorer.exe` load the native
ReactOS shell DLLs. The second stops Wine's own `explorer.exe` from taking
the shell window.

## 3. ReactOS shell files

Download the ReactOS 0.4.16 i386 zip from reactos.org, extract the cab, and
copy these files into `/usr/share/windowsnt/reactos/`:

| File in that folder | From |
| --- | --- |
| `explorer.exe` | ReactOS `explorer.exe` |
| `shell32.dll`, `browseui.dll`, `shdocvw.dll`, `shlwapi.dll`, `comctl32.dll`, `zipfldr.dll`, `msgina.dll` | ReactOS system32 |
| `comctl32-v6.dll` | ReactOS winsxs x86 common-controls v6 `comctl32.dll` |
| `tahoma.ttf`, `tahomabd.ttf`, `Marlett.ttf` | ReactOS fonts |
| `Nebula.bmp` | ReactOS wallpaper |

## 4. Win32 programs

Build both programs as 32-bit Windows PEs with mingw-w64 and copy them
into `/usr/share/windowsnt/`:

```sh
i686-w64-mingw32-gcc -O2 -mwindows -o setup.exe src/setup/setup.c -lcomctl32
i686-w64-mingw32-gcc -O2 -mwindows -o wnupdate.exe src/updater/wnupdate.c -lcomctl32
```

## 5. System files

1. Copy the `system/` tree into the build root as `/`:
   `cp -a system/. /`
2. Make the scripts executable. The copies in git have mode 644:
   `chmod 755 /usr/local/bin/wn-* /usr/local/lib/windowsnt/wn-* /usr/local/sbin/wn-*`
3. Write the target files:
   - `/usr/lib/windowsnt/arch` with `amd64` or `x86`
   - `/usr/lib/windowsnt/version` with `0.1`
4. Copy `build/iso/grub-live.cfg` to `/etc/windowsnt/grub-live.cfg`.

## 6. Kernel and initramfs

1. Emerge `sys-kernel/gentoo-kernel-bin` (kernel and modules).
2. Copy `/boot/vmlinuz-*` to `/usr/lib/windowsnt/boot/vmlinuz`.
3. Build one generic live initramfs with dracut:

```sh
dracut --force --no-hostonly --no-hostonly-cmdline \
    --add "dmsquash-live" \
    --omit "network iscsi nbd fcoe znetdump nfs cifs ssh-client" \
    /usr/lib/windowsnt/boot/initramfs.img <kernel-version>
```

## 7. Trim and build the ISO

Inside the container, with `build/` mounted:

```sh
build/prune.sh
build/mk-iso.sh amd64 0.1     # or: build/mk-iso.sh x86 0.1
```

Output goes to `/tmp/wn-iso/`:

- `windowsnt-0.1-<arch>.iso` (BIOS + UEFI for amd64, BIOS for x86)
- `windowsnt-0.1-<arch>-system.tar.zst`
- `SHA256SUMS`

## 8. Test in QEMU

`build/qtest.py` drives QEMU through QMP and a serial socket:

```sh
python3 build/qtest.py start -cdrom windowsnt-0.1-amd64.iso \
    -drive file=disk.qcow2,if=virtio,format=qcow2
python3 build/qtest.py shot screen1
python3 build/qtest.py wait "login:" 120
python3 build/qtest.py tail 30
python3 build/qtest.py stop
```

It needs `qemu-system-x86_64`, `magick` (ImageMagick) and KVM.

## Known gaps

- The Start menu does not open yet: `wn-shell-setup` runs `regsvr32` on the
  ReactOS shell DLLs, but the Start Menu COM class is not registered when the
  script runs. Registering by hand with the `regsvr32.exe` native overrides
  active in the same wineserver session did work.
- The x86 package build stopped with an error and was not finished.
- No ISO has been built, installed or booted yet.
