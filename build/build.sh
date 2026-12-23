#!/bin/bash
# Build the Windowsn't system bundle, live squashfs and bootable ISO for one
# target, inside a prepared Arch Linux (amd64) or Arch Linux 32 (x86) build
# root. The repository must be at /repo in that root (or set REPO).
#   usage: bash build/build.sh <amd64|x86> [version]
# Output: /tmp/wn-iso/windowsnt-<version>-<arch>.iso
#         /tmp/wn-iso/windowsnt-<version>-<arch>-system.tar.zst
#         /tmp/wn-iso/SHA256SUMS
set -euo pipefail
ARCH=${1:-amd64}
VERSION=${2:-0.1}
case "$ARCH" in amd64|x86) ;; *) echo "usage: build/build.sh <amd64|x86> [version]" >&2; exit 2 ;; esac
[ "$(id -u)" = 0 ] || { echo "error: run as root in the build root" >&2; exit 1; }
REPO=${REPO:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
WORK=/var/tmp/wn-build
WINE_VER=11.23
ROS_VER=0.4.16
ROS_SHA256=e5851510cf5b79ef51a76b8155dd5ef7faca1155f44d0a1d41c35b77ece4ce2a
ROS_DIR=/usr/share/windowsnt/reactos

die() { echo "error: $*" >&2; exit 1; }
pkgs() { grep -vE '^[[:space:]]*(#|$)' "$1" | tr '\n' ' '; }

echo "== packages =="
# A root made with pacman -r has no CA bundle until update-ca-trust runs.
if [ ! -s /etc/ssl/certs/ca-certificates.crt ] && command -v update-ca-trust >/dev/null; then
    update-ca-trust || true
fi
# shellcheck disable=SC2046
pacman -Sy --needed --noconfirm \
    $(pkgs "$REPO/build/arch/packages.$ARCH") $(pkgs "$REPO/build/arch/packages.build")
mkdir -p "$WORK"

echo "== system files =="
cp -a "$REPO/system/." /
chmod 755 /usr/local/bin/wn-* /usr/local/lib/windowsnt/wn-* /usr/local/sbin/wn-*
mkdir -p /usr/lib/windowsnt /usr/share/windowsnt /etc/windowsnt
echo "$ARCH" > /usr/lib/windowsnt/arch
echo "$VERSION" > /usr/lib/windowsnt/version
cp -f "$REPO/build/iso/grub-live.cfg" /etc/windowsnt/grub-live.cfg
systemctl enable wn-updated.service dhcpcd.service >/dev/null 2>&1 || true

echo "== ReactOS $ROS_VER shell files =="
mkdir -p "$ROS_DIR"
if [ ! -s "$ROS_DIR/explorer.exe" ] || [ ! -s "$ROS_DIR/comctl32-v6.dll" ]; then
    zip="$WORK/reactos.zip"
    [ -f "$zip" ] || curl -fL --retry 3 --connect-timeout 20 -o "$zip" \
        "https://github.com/reactos/reactos/releases/download/$ROS_VER-release/ReactOS-$ROS_VER-i386.zip"
    echo "$ROS_SHA256  $zip" | sha256sum -c -
    bsdtar -xf "$zip" -C "$WORK"
    iso="$WORK/ReactOS-$ROS_VER-i386.iso"
    [ -f "$iso" ] || die "ReactOS ISO not found in the zip"
    xorriso -osirrox on -indev "$iso" \
        -extract /reactos/explorer.exe "$ROS_DIR/explorer.exe" \
        -extract /reactos/system32/shell32.dll "$ROS_DIR/shell32.dll" \
        -extract /reactos/system32/browseui.dll "$ROS_DIR/browseui.dll" \
        -extract /reactos/system32/shdocvw.dll "$ROS_DIR/shdocvw.dll" \
        -extract /reactos/system32/shlwapi.dll "$ROS_DIR/shlwapi.dll" \
        -extract /reactos/system32/comctl32.dll "$ROS_DIR/comctl32.dll" \
        -extract /reactos/system32/zipfldr.dll "$ROS_DIR/zipfldr.dll" \
        -extract /reactos/system32/msgina.dll "$ROS_DIR/msgina.dll" \
        -extract /reactos/winsxs/x86_microsoft.windows.common-controls_6595b64144ccf1df_6.0.2600.2982_none_deadbeef/comctl32.dll "$ROS_DIR/comctl32-v6.dll" \
        -extract /reactos/Fonts/tahoma.ttf "$ROS_DIR/tahoma.ttf" \
        -extract /reactos/Fonts/tahomabd.ttf "$ROS_DIR/tahomabd.ttf" \
        -extract /reactos/Fonts/Marlett.ttf "$ROS_DIR/Marlett.ttf" \
        -extract /reactos/Web/Wallpaper/Nebula.bmp "$ROS_DIR/Nebula.bmp" \
        >/dev/null 2>&1 || true
    # The ReactOS ISO has file times in the year 2446. 32-bit user space (x86)
    # cannot stat files with times after 2038, so reset times and modes.
    chmod 644 "$ROS_DIR"/*
    touch "$ROS_DIR"/*
    for f in explorer.exe shell32.dll browseui.dll shdocvw.dll shlwapi.dll comctl32.dll \
             zipfldr.dll msgina.dll comctl32-v6.dll tahoma.ttf tahomabd.ttf Marlett.ttf Nebula.bmp; do
        [ -s "$ROS_DIR/$f" ] || die "missing ReactOS file: $f"
    done
fi

echo "== Win32 programs =="
i686-w64-mingw32-gcc -O2 -mwindows -o /usr/share/windowsnt/setup.exe \
    "$REPO/src/setup/setup.c" -lcomctl32
i686-w64-mingw32-gcc -O2 -mwindows -o /usr/share/windowsnt/wnupdate.exe \
    "$REPO/src/updater/wnupdate.c" -lcomctl32

echo "== Wine $WINE_VER =="
if [ ! -x /usr/bin/wine ]; then
    tarball="$WORK/wine-$WINE_VER.tar.xz"
    [ -f "$tarball" ] || curl -fL --retry 3 --connect-timeout 20 -o "$tarball" \
        "https://dl.winehq.org/wine/source/11.x/wine-$WINE_VER.tar.xz"
    rm -rf "$WORK/wine-$WINE_VER" "$WORK/wine-build"
    tar -C "$WORK" -xf "$tarball"
    for p in "$REPO"/build/patches/wine-"$WINE_VER"-*.patch; do
        echo "applying $(basename "$p")"
        patch -d "$WORK/wine-$WINE_VER" -p1 < "$p"
    done
    mkdir -p "$WORK/wine-build"
    cd "$WORK/wine-build"
    export CFLAGS="-O2 -pipe" CXXFLAGS="-O2 -pipe"
    conf=(--prefix=/usr --libdir=/usr/lib --disable-tests --enable-build-id)
    if [ "$ARCH" = amd64 ]; then
        # WoW64 build: 64-bit Unix side, 32-bit and 64-bit PE side.
        export CROSSCFLAGS="-O2 -pipe" CROSSCXXFLAGS="-O2 -pipe"
        conf+=(--enable-archs=x86_64,i386)
    fi
    "$WORK/wine-$WINE_VER/configure" "${conf[@]}"
    make -j"$(nproc)"
    make dlldir=/usr/lib/wine install
    cd /
    rm -rf "$WORK/wine-$WINE_VER" "$WORK/wine-build"
fi

echo "== kernel and initramfs =="
mkdir -p /usr/lib/windowsnt/boot
cp -f /boot/vmlinuz-linux /usr/lib/windowsnt/boot/vmlinuz
KVER=
for d in /usr/lib/modules/*; do KVER=$(basename "$d"); break; done
[ -n "$KVER" ] || die "no kernel modules in /usr/lib/modules"
dracut_args=(--force --no-hostonly --no-hostonly-cmdline
    --add "dmsquash-live"
    --omit "network iscsi nbd fcoe znetdump nfs cifs ssh-client")
if [ "$ARCH" = x86 ]; then
    # Arch Linux 32 has dracut 111. Its automatic "add all drivers and
    # filesystems" step installs nothing there: the =subdir module scan
    # returns no files and the kernel's modules.dep has relative paths.
    # The initramfs then held only the modules dracut names itself: no ext4,
    # so an installed system stopped at "Failed to mount /sysroot". Name the
    # drivers the installed system needs. Some of them (ahci, sd_mod, nvme,
    # xhci/ehci/ohci/uhci) are built into the Arch Linux 32 kernel; dracut
    # accepts those names and installs the modules that do exist.
    x86_drivers="sd_mod sr_mod sg ahci libahci ata_piix ata_generic pata_acpi nvme nvme_core"
    x86_drivers+=" usb-storage uas xhci-pci xhci-hcd ehci-pci ehci-hcd ohci-pci ohci-hcd uhci-hcd"
    x86_drivers+=" virtio_blk virtio_scsi virtio_pci vfat exfat ntfs3 isofs udf squashfs overlay loop"
    x86_drivers+=" hid_generic usbhid"
    dracut_args+=(--filesystems "ext4" --add-drivers "$x86_drivers")
fi
dracut "${dracut_args[@]}" /usr/lib/windowsnt/boot/initramfs.img "$KVER"
ls -lh /usr/lib/windowsnt/boot/

echo "== trim =="
bash "$REPO/build/prune.sh"

echo "== ISO =="
bash "$REPO/build/mk-iso.sh" "$ARCH" "$VERSION"
