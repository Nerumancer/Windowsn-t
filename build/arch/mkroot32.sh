#!/bin/bash
# Make an Arch Linux 32 (i686) build root on an x86_64 Arch Linux host.
# Needs pacman on the host (the host can be an Arch container too).
# Run as root.
#   usage: build/arch/mkroot32.sh <root-dir>
set -eu
DIR=${1:?usage: mkroot32.sh <root-dir>}
CONF=$(mktemp)
trap 'rm -f "$CONF"' EXIT
cat > "$CONF" << 'EOF'
[options]
Architecture = i686
SigLevel = Never
DisableSandbox

[core]
Server = https://mirror.math.princeton.edu/pub/archlinux32/i686/core
Server = https://mirror.clarkson.edu/archlinux32/i686/core
Server = https://mirror.ufscar.br/archlinux32/i686/core
Server = https://mirror.datacenter.by/pub/archlinux32/i686/core
Server = https://mirror.archlinux32.org/i686/core

[extra]
Server = https://mirror.math.princeton.edu/pub/archlinux32/i686/extra
Server = https://mirror.clarkson.edu/archlinux32/i686/extra
Server = https://mirror.ufscar.br/archlinux32/i686/extra
Server = https://mirror.datacenter.by/pub/archlinux32/i686/extra
Server = https://mirror.archlinux32.org/i686/extra
EOF
mkdir -p "$DIR/var/lib/pacman" "$DIR/var/cache/pacman/pkg"
pacman --config "$CONF" -r "$DIR" -Syy --noconfirm base
# The root keeps its own Arch Linux 32 pacman config for the build.
cat > "$DIR/etc/pacman.conf" << 'EOF'
[options]
Architecture = i686
SigLevel = Never
DisableSandbox

[core]
Include = /etc/pacman.d/mirrorlist32

[extra]
Include = /etc/pacman.d/mirrorlist32
EOF
mkdir -p "$DIR/etc/pacman.d"
cat > "$DIR/etc/pacman.d/mirrorlist32" << 'EOF'
Server = https://mirror.math.princeton.edu/pub/archlinux32/$arch/$repo
Server = https://mirror.clarkson.edu/archlinux32/$arch/$repo
Server = https://mirror.ufscar.br/archlinux32/$arch/$repo
Server = https://mirror.datacenter.by/pub/archlinux32/$arch/$repo
Server = https://mirror.franscorack.com/arch32/$arch/$repo
Server = https://de.mirror.archlinux32.org/$arch/$repo
Server = https://mirror.archlinux32.org/$arch/$repo
EOF
cp -L /etc/resolv.conf "$DIR/etc/resolv.conf"
"$DIR/usr/bin/ldconfig" -r "$DIR"
echo "root ready: $DIR"
