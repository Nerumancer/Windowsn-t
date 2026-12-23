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
# amd64: BIOS + UEFI, made by grub-mkrescue with xorriso.
# x86: BIOS only. The 32-bit xorriso 1.5.8 crashes with SIGSEGV when it
# starts to write the image, so grub-mkrescue calls a small wrapper instead.
# The wrapper keeps grub-mkrescue's files (GRUB modules and eltorito.img) and
# writes the BIOS El Torito ISO with cdrtools mkisofs.
if [ "$ARCH" = x86 ]; then
    WRAP=$(mktemp "$OUT/grub-xorriso.XXXXXX")
    cat > "$WRAP" << 'EOF'
#!/bin/bash
# Called by grub-mkrescue in place of xorriso. The -help probe goes to the
# real xorriso so grub-mkrescue finds its features. mkisofs makes the image.
if [ "$1" = "-as" ] && [ "$2" = "mkisofs" ] && [ "$3" = "-help" ]; then
    exec /usr/bin/xorriso "$@"
fi
grubdir=
for a in "$@"; do
    case "$a" in */grub.*) grubdir=$a ;; esac
done
[ -n "$grubdir" ] || { echo "no grub directory in the xorriso arguments" >&2; exit 1; }
stage="$WN_GRUB_STAGE"
rm -rf "$stage"
mkdir -p "$stage"
cp -a "$grubdir"/. "$stage"/
cp -a "$WN_ISO_TREE"/. "$stage"/
# BIOS only: leave out the EFI and HFS+ files that grub-mkrescue prepares.
rm -rf "$stage/efi" "$stage/efi.img" "$stage/System" "$stage/mach_kernel" "$stage/.disk"
exec mkisofs -quiet -r -J -joliet-long -l -iso-level 3 -V "$WN_VOLID" \
    -b boot/grub/i386-pc/eltorito.img -no-emul-boot -boot-load-size 4 -boot-info-table \
    -o "$WN_ISO_OUT" "$stage"
EOF
    chmod 755 "$WRAP"
    WN_GRUB_STAGE="$OUT/stage" WN_ISO_TREE="$ISO" WN_ISO_OUT="$OUT/$NAME.iso" WN_VOLID=WNISO \
        grub-mkrescue --xorriso="$WRAP" -o "$OUT/$NAME.iso" "$ISO" -- -volid WNISO 2>&1 | tail -3
    rm -rf "$OUT/stage" "$WRAP"
else
    grub-mkrescue -o "$OUT/$NAME.iso" "$ISO" -- -volid WNISO 2>&1 | tail -3
fi
ls -lh "$OUT/$NAME.iso"

(cd "$OUT" && sha256sum "$NAME.iso" "$NAME-system.tar.zst" > SHA256SUMS && cat SHA256SUMS)
echo "done: $OUT/$NAME.iso"
