#!/bin/bash
# Trim a prepared Windowsn't build root in place.
# Run as root inside the target build container, after all packages and
# Windowsn't files are installed. The target never compiles anything, so all
# build-only packages, docs, headers and unused firmware/modules go away.
set -eu

echo "== keeping runtime libraries =="
# winex11 and the X server need libgcc_s; Mesa's swrast (llvmpipe) needs
# libstdc++ and libLLVM. They live under /usr/lib/gcc and /usr/lib/llvm,
# which are removed below, so copy them next to the other system libraries.
LIBDIR=/usr/lib
[ -d /usr/lib64 ] && LIBDIR=/usr/lib64
for lib in libgcc_s.so.1 libstdc++.so.6; do
    f=$(find /usr/lib/gcc -maxdepth 6 -name "$lib" 2>/dev/null | head -n1)
    [ -n "$f" ] && cp -L "$f" "$LIBDIR/$lib" || true
done
llvm=$(find /usr/lib/llvm -maxdepth 4 -type f -name 'libLLVM.so.[0-9]*' 2>/dev/null | sort | tail -n1)
[ -n "$llvm" ] && cp -L "$llvm" "$LIBDIR/$(basename "$llvm")" || true

# Strip before the binutils go away.
echo "== stripping binaries =="
find /usr -xdev -type f -size +4k -print0 | xargs -0 -P "$(nproc)" -n 40 sh -c '
    for f; do
        [ "$(head -c 4 "$f" 2>/dev/null | od -An -tx1 | tr -d " \n")" = "7f454c46" ] || continue
        strip --strip-unneeded "$f" 2>/dev/null || true
    done' sh

echo "== removing build-only data =="
rm -rf /usr/src /usr/include /usr/lib/llvm* /usr/lib/gcc /usr/libexec/gcc /usr/lib/binutils* \
       /usr/lib/mingw* /usr/lib/portage /usr/lib/python* /usr/lib/perl* /usr/lib/pkgconfig \
       /usr/lib/eselect /usr/lib/dracut /usr/lib/cmake /usr/share/cmake* /usr/share/binutils-data \
       /usr/share/gcc-data /usr/share/sgml /usr/share/doc /usr/share/man /usr/share/info \
       /usr/share/gtk-doc /usr/share/clc /usr/share/i18n /usr/share/locale /usr/share/eselect \
       /usr/share/portage /usr/share/aclocal* /usr/share/autoconf* /usr/share/automake* \
       /usr/share/perl* /usr/share/wine-vanilla-11.23/man /usr/share/wine-vanilla-11.23/applications \
       /usr/lib/debug /var/db/repos /var/db/pkg/* /var/cache/* /var/tmp/* /var/log/* \
       /etc/portage 2>/dev/null || true

# Build tools and helpers that are not needed at run time.
for t in gcc g++ cpp clang clang++ clang-cpp lld ld.lld llvm- ld ld.bfd ld.gold as ar nm objcopy \
         objdump ranlib readelf size strings strip addr2line c++filt elfedit gprof \
         make cmake ctest cpack meson ninja pkg-config bison yacc flex m4 autoconf autoheader \
         autom4te autoreconf automake aclocal libtool libtoolize \
         python python3 pip pip3 perl xdotool Xvfb xorriso osirrox mkisofs dracut; do
    rm -rf /usr/bin/$t /usr/bin/$t-* /usr/bin/$t[0-9]* /usr/sbin/$t /usr/sbin/$t-* /usr/libexec/$t* 2>/dev/null || true
done
rm -rf /usr/lib/dracut /etc/dracut.conf.d /usr/lib/python-exec 2>/dev/null || true

echo "== trimming firmware =="
cd /usr/lib/firmware
rm -rf qcom nvidia netronome mellanox mrvl ath12k ti ti-connectivity dpaa2 qed cxgb4 liquidio \
       qca cypress cirrus intel/ipu intel/vsc intel/ish intel/qat intel/vpu 2>/dev/null || true

echo "== trimming kernel modules =="
for KV in /usr/lib/modules/*; do
    [ -d "$KV/kernel" ] || continue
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
rm -rf /usr/share/zoneinfo/posix /usr/share/zoneinfo/right 2>/dev/null || true

echo "== cleaning logs and caches =="
rm -rf /var/log/* /var/cache/* /var/tmp/* /tmp/* /root/.cache /root/.bash_history 2>/dev/null || true
# Refresh the linker cache after the library moves.
/usr/sbin/ldconfig 2>/dev/null || ldconfig 2>/dev/null || true
sync
echo "prune done"
du -sh /usr
