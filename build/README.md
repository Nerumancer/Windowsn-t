# Building Windowsn't 0.1

These steps build one target inside an Arch Linux (`amd64`) or Arch Linux 32
(`x86`) build root, as root. The base system and every package except Wine
come as prebuilt binaries from pacman. Wine 11.23 is compiled once per target
because of the two Windowsn't patches.

## 1. Build root

### amd64 (Arch Linux x86_64)

On an x86_64 Arch Linux host or Arch container, as root:

```sh
mkdir -p /srv/wn-amd64 && cd /srv/wn-amd64
curl -fLO https://geo.mirror.pkgbuild.com/iso/latest/archlinux-bootstrap-x86_64.tar.zst
tar --zstd -xf archlinux-bootstrap-x86_64.tar.zst
cp -a /path/to/Windowsn-t root.x86_64/repo
arch-chroot root.x86_64
```

Inside the chroot:

```sh
pacman-key --init
pacman-key --populate archlinux
pacman -Syu --noconfirm
cd /repo && bash build/build.sh amd64 0.1
```

The bootstrap ships an empty `root.x86_64/etc/pacman.d/mirrorlist`. Before the
first `pacman` call, write at least one line such as
`Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch` into it (and copy
`/etc/resolv.conf` into the root if DNS does not work there).

Without `arch-chroot`, bind the root onto itself first
(`mount --bind root.x86_64 root.x86_64`), then mount `/proc`, `/sys` and
`/dev` into `root.x86_64`, and use `chroot` instead. The bind hides the mounts
below it, so it must come first; pacman's CheckSpace needs the chroot root to
be a mount point. Copy `/srv/wn-amd64/root.x86_64/tmp/wn-iso/` out before
deleting the root.

### x86 (Arch Linux 32, i686)

On the same x86_64 Arch Linux host or container, as root:

```sh
bash build/arch/mkroot32.sh /srv/wn-x86
cp -a /path/to/Windowsn-t /srv/wn-x86/repo
arch-chroot /srv/wn-x86
```

Inside the chroot:

```sh
cd /repo && bash build/build.sh x86 0.1
```

`mkroot32.sh` needs `pacman` on the host. It installs `base` from
mirror.archlinux32.org with `pacman -r` and writes an i686 `pacman.conf` into
the new root. The x86 ISO boots on BIOS machines only.

## 2. What `build/build.sh` does

1. Installs `build/arch/packages.<arch>` and `build/arch/packages.build` with
   pacman.
2. Copies `system/` to `/`, writes `/usr/lib/windowsnt/arch` and
   `/usr/lib/windowsnt/version`, copies `build/iso/grub-live.cfg` and enables
   `wn-updated.service` and `dhcpcd.service`.
3. Downloads the ReactOS 0.4.16 i386 zip (SHA-256 checked), takes the needed
   shell files out of the ISO with xorriso and puts them in
   `/usr/share/windowsnt/reactos/`:

   | File in that folder | From the ReactOS ISO |
   | --- | --- |
   | `explorer.exe` | `/reactos/explorer.exe` |
   | `shell32.dll`, `browseui.dll`, `shdocvw.dll`, `shlwapi.dll`, `comctl32.dll`, `zipfldr.dll`, `msgina.dll` | `/reactos/system32/` |
   | `comctl32-v6.dll` | `/reactos/winsxs/x86_microsoft.windows.common-controls_6595b64144ccf1df_6.0.2600.2982_none_deadbeef/comctl32.dll` |
   | `tahoma.ttf`, `tahomabd.ttf`, `Marlett.ttf` | `/reactos/Fonts/` |
   | `Nebula.bmp` | `/reactos/Web/Wallpaper/` |

4. Builds both Win32 programs as 32-bit Windows PEs with mingw-w64:

   ```sh
   i686-w64-mingw32-gcc -O2 -mwindows -o setup.exe src/setup/setup.c -lcomctl32
   i686-w64-mingw32-gcc -O2 -mwindows -o wnupdate.exe src/updater/wnupdate.c -lcomctl32
   ```

5. Downloads Wine 11.23 source from dl.winehq.org, applies both patches from
   `build/patches/` and builds it with:

   ```sh
   ./configure --prefix=/usr --libdir=/usr/lib --disable-tests --enable-build-id
   ```

   The amd64 build adds `--enable-archs=x86_64,i386` (WoW64: 64-bit Unix side,
   32-bit and 64-bit PE side). The x86 build is plain 32-bit Wine. The patches
   apply to Wine 11.23. The first lets `ros-explorer.exe` load the native
   ReactOS shell DLLs. The second stops Wine's own `explorer.exe` from taking
   the shell window.

6. Copies `/boot/vmlinuz-linux` to `/usr/lib/windowsnt/boot/vmlinuz` and
   builds one generic live initramfs with dracut:

   ```sh
   dracut --force --no-hostonly --no-hostonly-cmdline \
       --add "dmsquash-live" \
       --omit "network iscsi nbd fcoe znetdump nfs cifs ssh-client" \
       /usr/lib/windowsnt/boot/initramfs.img <kernel-version>
   ```

   The `x86` build adds `--filesystems "ext4"` and an `--add-drivers` list
   (storage controllers, USB storage, `ext4`, `vfat`, `exfat`, `ntfs3`, `udf`,
   `squashfs`, `overlay`, `loop`, `virtio`). Arch Linux 32 ships dracut 111,
   whose automatic all-drivers step installs nothing there; without the list
   the initramfs had no `ext4` and an installed system stopped at
   "Failed to mount /sysroot".

7. Runs `build/prune.sh` (removes the build-only packages, pacman, docs,
   headers, static libraries and unused firmware/modules) and then
   `build/mk-iso.sh <arch> <version>`. The ISO tools (`squashfs-tools`,
   `libisoburn`, `mtools`, and `cdrtools` on `x86`) stay installed because
   `mk-iso.sh` runs after `prune.sh`. On `x86`, `grub-mkrescue` runs with an
   `--xorriso` wrapper that builds the BIOS El Torito image with `mkisofs`
   from cdrtools, because the Arch Linux 32 `xorriso` crashes when it writes
   the ISO.

The live system uses systemd: `mk-iso.sh` sets an autologin drop-in for
`getty@tty1` (root) and enables `serial-getty@ttyS0`; `/root/.bash_profile`
starts `wn-autostart`. `mk-iso.sh` builds the ISO with `grub-mkrescue`
(BIOS + UEFI for amd64, BIOS only for x86).

Output goes to `/tmp/wn-iso/`:

- `windowsnt-0.1-<arch>.iso` (BIOS + UEFI for amd64, BIOS for x86)
- `windowsnt-0.1-<arch>-system.tar.zst`
- `SHA256SUMS`

## 3. Test in QEMU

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

## 4. Release build on GitHub Actions

`.github/workflows/release.yml` builds both ISOs on `ubuntu-24.04` runners
with `build/ci-build.sh <arch> <version> <out-dir>`. That script downloads the
Arch Linux bootstrap, makes the Arch Linux build root (and, for `x86`, the
Arch Linux 32 root), runs `build/build.sh` there and copies the ISO and the
system bundle out.

The workflow starts on a `v*` tag push, or by hand (Actions → Release → Run
workflow) with a `tag` input. The two build jobs upload the ISO and the system
bundle to the release with that tag. A last job writes `SHA256SUMS` from the
checksums of all four files. The release must exist before the upload. The
0.1 release files were built from tag `v0.1`.

## Known gaps

- Local builds from source slightly earlier than the release (`build/build.sh`
  directly, not `build/ci-build.sh`) were tested in QEMU (BIOS): live boot,
  install and first boot of the installed system work on both targets. The
  CI-built release files were not boot-tested. No UEFI boot test and no
  real-hardware test.
- The updater desklet and the update helper were not run on the release files.
- Folder windows of the ReactOS shell and the desktop right-click menu are not
  checked yet.
- The full update path (one GitHub release to the next) is not tested yet.
- Wine is the slow part of the build. Most of the build time is one `make`.
