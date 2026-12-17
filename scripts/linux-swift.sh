#!/bin/bash
# Tests BuzzMasterCore on Linux and checks the grammar of the Mac part.
# For Ubuntu without a Swift compiler: puts one from a newer Ubuntu into its own folder. Needs root.
set -euo pipefail
cd "$(dirname "$0")/.."
root=${SWIFT_ROOT:-/opt/swift}

if [ ! -f "$root/ready" ]; then
  command -v debootstrap >/dev/null || { apt-get update -q >/dev/null 2>&1 || true; apt-get install -y -q debootstrap >/dev/null; }
  [ -e /usr/share/debootstrap/scripts/resolute ] || ln -s gutsy /usr/share/debootstrap/scripts/resolute
  echo "Installing Swift into $root, this takes a few minutes."
  debootstrap --variant=minbase --components=main,universe \
    --include=ca-certificates,swiftlang,git,g++,libc6-dev resolute "$root" http://archive.ubuntu.com/ubuntu >"/tmp/debootstrap.log" 2>&1 ||
    { tail -5 /tmp/debootstrap.log; exit 1; }
  library=$(find "$root" -name libswiftCore.so | head -1)
  dirname "${library#"$root"}" >"$root/etc/ld.so.conf.d/swift.conf"
  chroot "$root" ldconfig
  touch "$root/ready"
fi

mkdir -p "$root/work"
mountpoint -q "$root/proc" || mount -t proc proc "$root/proc"
mountpoint -q "$root/dev" || mount --bind /dev "$root/dev"
mount --bind "$PWD" "$root/work"
trap 'umount "$root/work"' EXIT
chroot "$root" bash -c '
  cd /work
  for file in Sources/BuzzMaster/*.swift Tests/BuzzMasterTests/*.swift; do swiftc -frontend -parse "$file" || exit 1; done
  echo "Grammar of the Mac part: ok"
  swift test --scratch-path /tmp/buzzmaster-build 2>&1' | grep -E "ok$|error|warning|failed|Executed"
