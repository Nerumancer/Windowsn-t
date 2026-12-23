#!/bin/bash
# Windowsn't installer backend. Runs as root in the live environment.
# Reads /tmp/wn-live/answers.txt, writes /tmp/wn-live/progress.txt.
set -u
LIVE=/tmp/wn-live
ANS="$LIVE/answers.txt"
MNT=/mnt/wnroot
MEDIA=/run/wn-media
LOG=/tmp/wn-live/install.log

say() { # state percent message
    local tmp="$LIVE/.progress.$$"
    {
        echo "state=$1"
        echo "percent=$2"
        echo "message=$3"
    } > "$tmp"
    mv -f "$tmp" "$LIVE/progress.txt"
    echo "$(date '+%H:%M:%S') $1 $2 $3" >> "$LOG"
}

fail() {
    say error 0 "$1"
    echo "ERROR: $1" >> "$LOG"
    exit 1
}

kv() { # file key default
    local v
    v=$(grep -m1 "^$2=" "$1" 2>/dev/null | cut -d= -f2-)
    echo "${v:-$3}"
}

partdev() { # disk n
    case "$1" in
        *[0-9]) echo "${1}p$2" ;;
        *) echo "${1}$2" ;;
    esac
}

say installing 5 "Preparing the disk..."

[ -f "$ANS" ] || fail "No answers file found."
DISK=$(kv "$ANS" disk "")
HOST=$(kv "$ANS" hostname "windowsnt-pc")
USERNAME=$(kv "$ANS" username "user")
ARCH=$(kv "$ANS" arch "amd64")
MODE=$(kv "$ANS" mode "bios")
VERSION=$(kv "$ANS" version "0.1")
[ -n "$DISK" ] && [ -b "$DISK" ] || fail "The selected disk does not exist."
case "$DISK" in
    /dev/loop*|/dev/sr*|/dev/ram*|/dev/zram*) fail "The selected disk is not a hard disk." ;;
esac
BUNDLE=$(ls "$MEDIA"/*-"$ARCH"-system.tar.zst 2>/dev/null | head -n1)
if [ -z "$BUNDLE" ]; then
    BUNDLE=$(ls /run/initramfs/live/*-"$ARCH"-system.tar.zst 2>/dev/null | head -n1)
fi
[ -n "$BUNDLE" ] || fail "The system bundle for $ARCH is not on the install media."

# Make sure nothing from the target disk is mounted.
for p in "$DISK"?*; do
    [ -b "$p" ] || continue
    umount "$p" 2>/dev/null || true
done
swapoff "$DISK"?* 2>/dev/null || true

P1=$(partdev "$DISK" 1)
P2=$(partdev "$DISK" 2)
P3=$(partdev "$DISK" 3)

wipefs -a "$DISK" >> "$LOG" 2>&1 || true
say installing 10 "Creating partitions..."
sfdisk --quiet --wipe always --wipe-partitions always "$DISK" >> "$LOG" 2>&1 << 'EOF' || fail "Cannot partition $DISK."
label: gpt
start=2048, size=4096, type=21686148-6449-6E6F-744E-656564454649, name="BIOS boot"
start=6144, size=1048576, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B, name="EFI System"
type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, name="Windowsn't"
EOF
blockdev --rereadpt "$DISK" >> "$LOG" 2>&1 || true
for i in $(seq 1 30); do
    [ -b "$P1" ] && [ -b "$P2" ] && [ -b "$P3" ] && break
    partx -u "$DISK" >> "$LOG" 2>&1 || true
    sleep 0.5
done
[ -b "$P3" ] || fail "The new partitions did not appear."

say installing 15 "Formatting the disk..."
mkfs.vfat -F 32 -n WNESP "$P2" >> "$LOG" 2>&1 || fail "Cannot format the EFI partition."
mkfs.ext4 -q -F -L WNROOT "$P3" >> "$LOG" 2>&1 || fail "Cannot format the system partition."

mkdir -p "$MNT"
mount "$P3" "$MNT" || fail "Cannot mount the system partition."
mkdir -p "$MNT/boot/efi" "$MNT/dev/shm" "$MNT/dev/pts" "$MNT/proc" "$MNT/sys" "$MNT/tmp" "$MNT/run" "$MNT/home"
mount "$P2" "$MNT/boot/efi" || fail "Cannot mount the EFI partition."

say installing 25 "Copying Windowsn't $VERSION ($ARCH) to the disk..."
if ! zstd -dc "$BUNDLE" | tar -xpf - -C "$MNT" >> "$LOG" 2>&1; then
    fail "Cannot unpack the system bundle."
fi
[ -x "$MNT/usr/bin/bash" ] || fail "The copied system is not complete."
[ -d "$MNT/usr/lib/windowsnt" ] || fail "The copied system is not complete."

say installing 70 "Setting up the computer..."
RUUID=$(blkid -s UUID -o value "$P3")
EUUID=$(blkid -s UUID -o value "$P2")
[ -n "$RUUID" ] && [ -n "$EUUID" ] || fail "Cannot read the partition IDs."

cat > "$MNT/etc/fstab" << EOF
UUID=$RUUID\t/\text4\tdefaults,noatime\t0 1
UUID=$EUUID\t/boot/efi\tvfat\tumask=0077\t0 2
proc\t/proc\tproc\tdefaults\t0 0
sysfs\t/sys\tsysfs\tdefaults\t0 0
devpts\t/dev/pts\tdevpts\tdefaults,gid=5,mode=620\t0 0
tmpfs\t/dev/shm\ttmpfs\tdefaults,nosuid,nodev\t0 0
tmpfs\t/tmp\ttmpfs\tdefaults,nosuid,nodev\t0 0
EOF

echo "$HOST" > "$MNT/etc/hostname"

# Give this install its own machine ID. The bundle ships it "uninitialized",
# which would start the systemd-firstboot wizard on the first boot.
if [ -f "$MNT/etc/machine-id" ]; then
    tr -d '-' < /proc/sys/kernel/random/uuid > "$MNT/etc/machine-id"
fi
ln -sf /dev/null "$MNT/etc/systemd/system/systemd-firstboot.service"

# Create the user and the home folder. The skel files start the session.
GROUPS=""
for g in wheel audio video input usb plugdev render; do
    if grep -q "^$g:" "$MNT/etc/group"; then
        GROUPS="${GROUPS:+$GROUPS,}$g"
    fi
done
if ! chroot "$MNT" useradd -m -s /bin/bash ${GROUPS:+-G "$GROUPS"} "$USERNAME" >> "$LOG" 2>&1; then
    fail "Cannot create the user $USERNAME."
fi
mkdir -p "$MNT/root"
chmod 700 "$MNT/root"

# Auto-login on the first console, then startx from .bash_profile.
# Enable getty@tty1 explicitly: the systemd getty generator does not always
# start it on a plain (console-less) kernel command line.
mkdir -p "$MNT/etc/systemd/system/getty@tty1.service.d" "$MNT/etc/systemd/system/getty.target.wants"
ln -sf /usr/lib/systemd/system/getty@.service "$MNT/etc/systemd/system/getty.target.wants/getty@tty1.service"
cat > "$MNT/etc/systemd/system/getty@tty1.service.d/autologin.conf" << 'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty -o '-p -f -- \\u' --noclear --autologin WNUSERNAME %I $TERM
EOF
sed -i "s/WNUSERNAME/$USERNAME/" "$MNT/etc/systemd/system/getty@tty1.service.d/autologin.conf"

# System services.
chmod +x "$MNT/usr/local/bin/"wn-* "$MNT/usr/local/lib/windowsnt/"wn-* "$MNT/usr/local/sbin/"wn-* 2>/dev/null || true
chroot "$MNT" systemctl enable wn-updated.service dhcpcd.service >> "$LOG" 2>&1 || true

say installing 80 "Installing the boot loader..."
mkdir -p "$MNT/boot/grub"
cat > "$MNT/boot/grub/grub.cfg" << EOF
set timeout=3
set default=0
insmod part_gpt
insmod ext2
menuentry "Windowsn't $VERSION" {
    search --no-floppy --set=root --file /usr/lib/windowsnt/boot/vmlinuz
    linux /usr/lib/windowsnt/boot/vmlinuz root=UUID=$RUUID ro quiet loglevel=3
    initrd /usr/lib/windowsnt/boot/initramfs.img
}
menuentry "Windowsn't $VERSION (verbose)" {
    search --no-floppy --set=root --file /usr/lib/windowsnt/boot/vmlinuz
    linux /usr/lib/windowsnt/boot/vmlinuz root=UUID=$RUUID ro loglevel=7
    initrd /usr/lib/windowsnt/boot/initramfs.img
}
EOF

if [ -d /sys/firmware/efi ] && [ "$ARCH" = "amd64" ]; then
    mkdir -p "$MNT/boot/efi/EFI/BOOT"
    cat > "$MNT/boot/efi/EFI/BOOT/grub.cfg" << 'EOF'
search --no-floppy --set=root --file /boot/grub/grub.cfg
set prefix=($root)/boot/grub
configfile ($root)/boot/grub/grub.cfg
EOF
    if ! grub-install --target=x86_64-efi --efi-directory="$MNT/boot/efi" \
            --boot-directory="$MNT/boot" --removable --no-nvram --recheck >> "$LOG" 2>&1; then
        fail "Cannot install the UEFI boot loader."
    fi
    # Rewrite the stub in case grub-install replaced it.
    cat > "$MNT/boot/efi/EFI/BOOT/grub.cfg" << 'EOF'
search --no-floppy --set=root --file /boot/grub/grub.cfg
set prefix=($root)/boot/grub
configfile ($root)/boot/grub/grub.cfg
EOF
    efibootmgr -c -d "$DISK" -p 2 -L "Windowsn't" -l '\EFI\BOOT\BOOTX64.EFI' >> "$LOG" 2>&1 || true
else
    if [ -d /sys/firmware/efi ]; then
        fail "UEFI install needs the amd64 ISO. Use the amd64 ISO or boot in BIOS mode."
    fi
    if ! grub-install --target=i386-pc --boot-directory="$MNT/boot" \
            --modules="part_gpt ext2" --recheck "$DISK" >> "$LOG" 2>&1; then
        fail "Cannot install the BIOS boot loader."
    fi
fi

sync
umount "$MNT/boot/efi" 2>/dev/null || true
umount "$MNT" 2>/dev/null || true
say done 100 "Setup is complete. Remove the install media and click Restart."
exit 0
