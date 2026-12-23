#!/bin/bash
# Trim a prepared Windowsn't build root in place (Arch Linux / Arch Linux 32).
# Run as root inside the build container, after build.sh has installed
# everything. The target never compiles anything, so build-only packages,
# pacman, docs, headers and unused firmware/modules go away.
set -eu

ARCH=$(cat /usr/lib/windowsnt/arch 2>/dev/null || echo amd64)
REPO=${REPO:-$(cd "$(dirname "$0")/.." && pwd)}
pkgs() { grep -vE '^[[:space:]]*(#|$)' "$1"; }

# Arch packages already ship stripped binaries, so strip only the ELF files of
# our Wine build. Never strip system libraries: stripping libc while it is in
# use broke the build root. PE .dll/.exe files are skipped by the magic check.
echo "== stripping binaries =="
{
    find /usr/lib/wine -type f 2>/dev/null
    find /usr/bin -maxdepth 1 -type f \( -name 'wine*' -o -name 'widl' -o -name 'wmc' \
        -o -name 'wrc' -o -name 'msidb' -o -name 'winedump' \) 2>/dev/null
} | tr '\n' '\0' | xargs -0 -r -P "$(nproc)" -n 40 sh -c '
    for f; do
        [ "$(head -c 4 "$f" 2>/dev/null | od -An -tx1 | tr -d " \n")" = "7f454c46" ] || continue
        strip --strip-unneeded "$f" 2>/dev/null || true
    done' sh

echo "== removing build-only packages =="
# The ISO tools stay installed: mk-iso.sh runs after this script and needs
# mksquashfs, xorriso, mtools, and mkisofs for the x86 ISO.
runtime="$(pkgs "$REPO/build/arch/packages.$ARCH" | tr '\n' ' ') squashfs-tools libisoburn mtools cdrtools "
# The base metapackage blocks removal of packages it lists as dependencies.
pacman -Rdd --noconfirm base >/dev/null 2>&1 || true
remove=()
while read -r p; do
    [ -n "$p" ] || continue
    pacman -Qq "$p" >/dev/null 2>&1 || continue
    case " $runtime " in *" $p "*) continue ;; esac
    remove+=("$p")
done < <(pkgs "$REPO/build/arch/packages.build")
# Packages that pacman itself needs (libarchive) fail here and are removed
# together with pacman below. No -Rdd here: it would break pacman midway.
for p in "${remove[@]}"; do
    pacman -Rns --noconfirm "$p" >/dev/null 2>&1 || true
done
orphans=$(pacman -Qdtq 2>/dev/null || true)
if [ -n "$orphans" ]; then
    pacman -Rns --noconfirm $orphans >/dev/null 2>&1 || true
fi

echo "== removing pacman =="
if pacman -Qq pacman >/dev/null 2>&1; then
    pacman -Rns --noconfirm pacman >/dev/null 2>&1 || \
        pacman -Rdd --noconfirm $(pacman -Qq | grep -E '^(pacman|libalpm|archlinux-keyring|pacman-mirrorlist)$' || true) >/dev/null 2>&1 || true
fi
rm -rf /etc/pacman.conf /etc/pacman.d /etc/makepkg.conf /var/lib/pacman /var/cache/pacman \
       /usr/share/libalpm /usr/share/pacman 2>/dev/null || true

echo "== removing build-only data =="
rm -rf /usr/src /usr/include /usr/lib/pkgconfig /usr/share/pkgconfig /usr/share/aclocal* \
       /usr/lib/gcc /usr/lib/gcc-lib /usr/*-w64-mingw32 /usr/lib/mingw* /usr/lib/llvm* \
       /usr/lib/python* /usr/lib/perl* /usr/share/perl* /usr/lib/cmake /usr/share/cmake* \
       /usr/share/sgml /usr/share/doc /usr/share/man /usr/share/info /usr/share/gtk-doc \
       /usr/share/i18n /usr/share/locale /usr/share/gettext /usr/share/help \
       /usr/lib/dracut /etc/dracut.conf.d /usr/lib/initcpio /etc/mkinitcpio* \
       /usr/lib/debug /var/cache/* /var/log/* 2>/dev/null || true

# Build tools and helpers that are not needed at run time.
for t in gcc g++ cpp cc clang clang++ ld ld.bfd ld.gold as ar nm objcopy objdump ranlib \
         readelf size strings strip addr2line c++filt elfedit gprof gcov gcov-dump gcov-tool \
         make cmake ctest cpack meson ninja pkg-config pkgconf bison yacc flex m4 \
         autoconf autoheader autom4te autoreconf automake aclocal libtool libtoolize \
         python python3 pip pip3 perl \
         dracut mkinitcpio mkinitcpio-install lsinitcpio xdotool Xvfb \
         pacman pacman-conf pacman-key makepkg repo-add repo-remove vercmp; do
    rm -rf /usr/bin/$t /usr/bin/$t-* /usr/bin/$t[0-9]* /usr/sbin/$t /usr/sbin/$t-* /usr/libexec/$t* 2>/dev/null || true
done
rm -f /usr/bin/*-w64-mingw32-* 2>/dev/null || true

echo "== trimming firmware =="
if [ -d /usr/lib/firmware ]; then
    cd /usr/lib/firmware
    rm -rf qcom nvidia netronome mellanox mrvl ath12k ti ti-connectivity dpaa2 qed cxgb4 liquidio \
           qca cypress cirrus intel/ipu intel/vsc intel/ish intel/qat intel/vpu 2>/dev/null || true
fi

echo "== trimming kernel modules =="
for KV in /usr/lib/modules/*; do
    [ -d "$KV/kernel" ] || continue
    rm -f "$KV/build" "$KV/source"
    K="$KV/kernel"
    rm -rf "$K/drivers/infiniband" "$K/drivers/gpu/drm/nouveau" "$K/drivers/gpu/drm/tests" \
           "$K/drivers/net/ethernet/mellanox" "$K/drivers/net/ethernet/qlogic" \
           "$K/drivers/net/ethernet/chelsio" "$K/drivers/net/ethernet/sfc" \
           "$K/drivers/net/ethernet/netronome" "$K/drivers/net/ethernet/marvell" \
           "$K/drivers/media/pci" "$K/drivers/media/platform" "$K/drivers/media/spi" \
           "$K/drivers/media/test-drivers" "$K/drivers/media/rc" "$K/drivers/media/i2c" \
           "$K/drivers/media/firewire" 2>/dev/null || true
    depmod -a "$(basename "$KV")" 2>/dev/null || true
done

echo "== removing static libraries and docs =="
find /usr /etc -xdev -name '*.a' -delete 2>/dev/null || true
find /usr -xdev -type d -name '__pycache__' -exec rm -rf {} + 2>/dev/null || true
rm -rf /usr/share/zoneinfo/posix /usr/share/zoneinfo/right /boot/* 2>/dev/null || true

echo "== cleaning logs and caches =="
# Do not wipe /tmp here: a build chroot often shares /tmp with its host.
rm -rf /var/log/* /var/cache/* /var/tmp/* /root/.cache /root/.bash_history 2>/dev/null || true
sync
echo "prune done"
du -sh /usr
