#!/bin/bash
# Build one Windowsn't ISO on a Debian/Ubuntu CI machine (for example a GitHub
# Actions ubuntu-24.04 runner), as root, without an Arch Linux host. It makes
# an Arch Linux bootstrap chroot (and, for x86, an Arch Linux 32 root inside
# it), runs build/build.sh there and copies the results to <out-dir>.
#   usage: build/ci-build.sh <amd64|x86> <version> <out-dir>
set -euo pipefail
ARCH=${1:-}
VERSION=${2:-}
OUT=${3:-}
case "$ARCH" in amd64|x86) ;; *) echo "usage: ci-build.sh <amd64|x86> <version> <out-dir>" >&2; exit 2 ;; esac
[ -n "$VERSION" ] && [ -n "$OUT" ] || { echo "usage: ci-build.sh <amd64|x86> <version> <out-dir>" >&2; exit 2; }
[ "$(id -u)" = 0 ] || { echo "error: ci-build.sh must run as root" >&2; exit 1; }
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
BOOT_URL=https://geo.mirror.pkgbuild.com/iso/latest/archlinux-bootstrap-x86_64.tar.zst
die() { echo "error: $*" >&2; exit 1; }

mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
# The build root lives on the same filesystem as the output directory, so the
# caller can pick a disk with enough free space.
WORK=$(mktemp -d "$OUT/.work.XXXXXX")
cleanup() {
    # Lazy-unmount every mount below $WORK, deepest path first. Helper daemons
    # started in a chroot (gpg-agent from pacman-key) can keep /proc and /dev
    # busy. Never rm a tree that still has mounts: /dev is a bind mount, so rm
    # would delete the host's device nodes.
    local m
    {
        awk -v w="$WORK" '$5 == w || index($5, w "/") == 1 { print $5 }' /proc/self/mountinfo 2>/dev/null || true
        findmnt -rn -o TARGET -R "$WORK" 2>/dev/null || true
        printf '%s\n' \
            "$WORK/root.x86_64/srv/wn-x86/sys" "$WORK/root.x86_64/srv/wn-x86/proc" "$WORK/root.x86_64/srv/wn-x86/dev" \
            "$WORK/root.x86_64/sys" "$WORK/root.x86_64/proc" "$WORK/root.x86_64/dev" "$WORK/root.x86_64"
    } | awk 'NF' | awk '{ print length, $0 }' | sort -rn | cut -d' ' -f2- |
    while IFS= read -r m; do
        umount -l "$m" 2>/dev/null || true
    done
    if [ -n "$(awk -v w="$WORK" '$5 == w || index($5, w "/") == 1 { print $5 }' /proc/self/mountinfo 2>/dev/null)" ]; then
        echo "warning: mounts remain under $WORK; leaving it in place" >&2
        return 0
    fi
    rm -rf "$WORK" 2>/dev/null || true
}
trap cleanup EXIT

echo "== Arch Linux bootstrap =="
cd "$WORK"
curl -fL --retry 3 --connect-timeout 20 -o bootstrap.tar.zst "$BOOT_URL"
tar --zstd -xf bootstrap.tar.zst
BOOT=$WORK/root.x86_64
[ -x "$BOOT/usr/bin/pacman" ] || die "the bootstrap has no pacman"
cp -L /etc/resolv.conf "$BOOT/etc/resolv.conf"
# The bootstrap ships an empty mirrorlist (all mirrors commented out). Write
# one before the first pacman call, or pacman reports "no servers configured
# for repository".
cat > "$BOOT/etc/pacman.d/mirrorlist" << 'EOF'
Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch
Server = https://mirror.rackspace.com/archlinux/$repo/os/$arch
Server = https://mirrors.kernel.org/archlinux/$repo/os/$arch
Server = https://mirror.leaseweb.net/archlinux/$repo/os/$arch
EOF
# pacman's CheckSpace (on in the stock pacman.conf) needs the chroot root to
# be a mount point, or it cannot find the mount of /var/cache/pacman and stops
# with "could not determine cachedir mount point". Bind the root onto itself
# first, as arch-chroot does: the bind hides the mounts below it, so /dev,
# /proc and /sys must be mounted on top afterwards.
mount --bind "$BOOT" "$BOOT"
mount --rbind /dev "$BOOT/dev"
mount -t proc proc "$BOOT/proc"
mount -t sysfs sys "$BOOT/sys"
cp -a "$REPO" "$BOOT/repo"

if [ "$ARCH" = amd64 ]; then
    echo "== build amd64 =="
    chroot "$BOOT" /bin/bash -c "
        set -e
        pacman-key --init
        pacman-key --populate archlinux
        pacman -Syu --noconfirm
        cd /repo && bash build/build.sh amd64 $VERSION
    "
    RES=$BOOT/tmp/wn-iso
else
    echo "== Arch Linux 32 root =="
    chroot "$BOOT" /bin/bash -c "cd /repo && bash build/arch/mkroot32.sh /srv/wn-x86"
    X=$BOOT/srv/wn-x86
    [ -x "$X/usr/bin/pacman" ] || die "the Arch Linux 32 root has no pacman"
    cp -a "$REPO" "$X/repo"
    mount --rbind /dev "$X/dev"
    mount -t proc proc "$X/proc"
    mount -t sysfs sys "$X/sys"
    echo "== build x86 =="
    chroot "$X" /bin/bash -c "cd /repo && bash build/build.sh x86 $VERSION"
    RES=$X/tmp/wn-iso
fi

for f in "windowsnt-$VERSION-$ARCH.iso" "windowsnt-$VERSION-$ARCH-system.tar.zst"; do
    [ -s "$RES/$f" ] || die "missing build output: $f"
    cp -f "$RES/$f" "$OUT/$f"
done
echo "== done =="
ls -lh "$OUT/windowsnt-$VERSION-$ARCH.iso" "$OUT/windowsnt-$VERSION-$ARCH-system.tar.zst"
