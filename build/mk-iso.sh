#!/bin/bash
# Build the system bundle, the live squashfs and the bootable ISO.
# Run as root inside the trimmed target build root (after prune.sh).
#   usage: mk-iso.sh <arch> <version>
# Output: /tmp/wn-iso/windowsnt-<version>-<arch>.iso
#         /tmp/wn-iso/windowsnt-<version>-<arch>-system.tar.zst
#         /tmp/wn-iso/SHA256SUMS
set -eu
ARCH=${1:-amd64}
VERSION=${2:-0.1}
OUT=/tmp/wn-iso
NAME="windowsnt-$VERSION-$ARCH"
ISO="$OUT/iso"
rm -rf "$OUT"
mkdir -p "$ISO/LiveOS" "$ISO/boot/grub" "$ISO/usr/lib/windowsnt/boot"

echo "== system bundle =="
# The bundle holds the installed system: no /home, /root, /var, /boot and no
# runtime directories. The installer unpacks it to the target disk; the updater
# only takes /usr out of it.
tar -C / --one-file-system --numeric-owner -cpf - \
    --exclude=./proc --exclude=./sys --exclude=./dev --exclude=./run --exclude=./tmp \
    --exclude=./mnt --exclude=./media --exclude=./boot --exclude=./home --exclude=./root \
    --exclude=./lost+found --exclude=./var/tmp --exclude=./var/cache --exclude=./var/log \
    --exclude=./etc/windowsnt/live --exclude=./usr.new --exclude=./usr.prev \
    . | zstd -T0 -12 -q -o "$OUT/$NAME-system.tar.zst"
ls -lh "$OUT/$NAME-system.tar.zst"

echo "== live root tweaks =="
mkdir -p /etc/windowsnt /root
: > /etc/windowsnt/live
printf 'hostname="windowsnt-live"\n' > /etc/conf.d/hostname
echo windowsnt-live > /etc/hostname
sed -E 's|^c1:.*|c1:12345:respawn:/sbin/agetty --noclear --autologin root 38400 tty1 linux|' /etc/inittab > /etc/inittab.new
mv /etc/inittab.new /etc/inittab
grep -q '^s0:' /etc/inittab || echo 's0:12345:respawn:/sbin/agetty --noclear --autologin root 115200 ttyS0 vt100' >> /etc/inittab
cat > /root/.bash_profile << 'EOF'
if [ -x /usr/local/bin/wn-autostart ]; then
    /usr/local/bin/wn-autostart
fi
EOF
chmod 600 /root/.bash_profile
cat /etc/inittab | grep -E '^(c1|s0):'

echo "== live squashfs =="
mksquashfs / "$ISO/LiveOS/squashfs.img" -noappend -comp zstd -Xcompression-level 15 \
    -wildcards -e 'proc' 'sys' 'dev' 'run' 'tmp' 'mnt' 'media' 'boot' 'lost+found' \
    'var/tmp' 'var/cache' 'var/log' 'usr.new' 'usr.prev' >/dev/null
ls -lh "$ISO/LiveOS/squashfs.img"

echo "== ISO tree =="
cp -f /usr/lib/windowsnt/boot/vmlinuz /usr/lib/windowsnt/boot/initramfs.img "$ISO/usr/lib/windowsnt/boot/"
cp -f "$OUT/$NAME-system.tar.zst" "$ISO/"
cp -f /boot/grub-live.cfg "$ISO/boot/grub/grub.cfg" 2>/dev/null || cp -f /etc/windowsnt/grub-live.cfg "$ISO/boot/grub/grub.cfg"
(cd "$ISO" && sha256sum LiveOS/squashfs.img "$NAME-system.tar.zst" usr/lib/windowsnt/boot/* > SHA256SUMS.media)

echo "== ISO =="
grub-mkrescue -o "$OUT/$NAME.iso" "$ISO" -- -volid WNISO 2>&1 | tail -3
ls -lh "$OUT/$NAME.iso"

(cd "$OUT" && sha256sum "$NAME.iso" "$NAME-system.tar.zst" > SHA256SUMS && cat SHA256SUMS)
echo "done: $OUT/$NAME.iso"
