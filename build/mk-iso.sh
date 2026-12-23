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

# Undo live tweaks from a previous run so the bundle stays clean.
rm -rf /etc/systemd/system/getty@tty1.service.d
rm -f /etc/systemd/system/getty.target.wants/serial-getty@ttyS0.service \
    /etc/systemd/system/getty.target.wants/getty@tty1.service \
    /etc/systemd/system/systemd-firstboot.service \
    /root/.bash_profile /etc/hostname /etc/windowsnt/live
if [ -f /etc/machine-id ]; then echo uninitialized > /etc/machine-id; fi

echo "== system bundle =="
# The bundle holds the installed system: no /home, /root, /var, /boot and no
# runtime directories. The installer unpacks it to the target disk; the updater
# only takes /usr out of it. /repo (the build scripts) stays out too.
tar -C / --one-file-system --numeric-owner -cpf - \
    --exclude=./proc --exclude=./sys --exclude=./dev --exclude=./run --exclude=./tmp \
    --exclude=./mnt --exclude=./media --exclude=./boot --exclude=./home --exclude=./root \
    --exclude=./repo --exclude=./lost+found --exclude=./var/tmp --exclude=./var/cache --exclude=./var/log \
    --exclude=./etc/windowsnt/live --exclude=./usr.new --exclude=./usr.prev \
    . | zstd -T0 -12 -q -o "$OUT/$NAME-system.tar.zst"
ls -lh "$OUT/$NAME-system.tar.zst"

echo "== live root tweaks =="
mkdir -p /etc/windowsnt /root /etc/systemd/system/getty@tty1.service.d /etc/systemd/system/getty.target.wants
: > /etc/windowsnt/live
echo windowsnt-live > /etc/hostname
cat > /etc/systemd/system/getty@tty1.service.d/autologin.conf << 'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty -o '-p -f -- \\u' --noclear --autologin root %I $TERM
EOF
# The getty generator starts getty@tty1 only when /dev/console is a virtual
# terminal. With console=ttyS0 last it is the serial port, so enable tty1
# (for the autologin desktop) and the serial port explicitly.
ln -sf /usr/lib/systemd/system/getty@.service /etc/systemd/system/getty.target.wants/getty@tty1.service
ln -sf /usr/lib/systemd/system/serial-getty@.service /etc/systemd/system/getty.target.wants/serial-getty@ttyS0.service
# No machine-id means the systemd-firstboot wizard would grab the console.
printf '0123456789abcdef0123456789abcdef\n' > /etc/machine-id
ln -sf /dev/null /etc/systemd/system/systemd-firstboot.service
cat > /root/.bash_profile << 'EOF'
if [ -x /usr/local/bin/wn-autostart ]; then
    /usr/local/bin/wn-autostart
fi
EOF
chmod 600 /root/.bash_profile
cat /etc/systemd/system/getty@tty1.service.d/autologin.conf

echo "== live squashfs =="
mksquashfs / "$ISO/LiveOS/squashfs.img" -noappend -comp zstd -Xcompression-level 15 \
    -wildcards -e 'proc' 'sys' 'dev' 'run' 'tmp' 'mnt' 'media' 'boot' 'lost+found' \
    'var/tmp' 'var/cache' 'var/log' 'usr.new' 'usr.prev' 'repo' >/dev/null
ls -lh "$ISO/LiveOS/squashfs.img"

echo "== ISO tree =="
cp -f /usr/lib/windowsnt/boot/vmlinuz /usr/lib/windowsnt/boot/initramfs.img "$ISO/usr/lib/windowsnt/boot/"
cp -f "$OUT/$NAME-system.tar.zst" "$ISO/"
cp -f /etc/windowsnt/grub-live.cfg "$ISO/boot/grub/grub.cfg"
(cd "$ISO" && sha256sum LiveOS/squashfs.img "$NAME-system.tar.zst" usr/lib/windowsnt/boot/* > SHA256SUMS.media)

echo "== ISO =="
# amd64: BIOS + UEFI. x86: BIOS only (Arch Linux 32 grub has no EFI platform).
grub-mkrescue -o "$OUT/$NAME.iso" "$ISO" -- -volid WNISO 2>&1 | tail -3
ls -lh "$OUT/$NAME.iso"

(cd "$OUT" && sha256sum "$NAME.iso" "$NAME-system.tar.zst" > SHA256SUMS && cat SHA256SUMS)
echo "done: $OUT/$NAME.iso"
