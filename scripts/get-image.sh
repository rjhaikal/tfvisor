#!/usr/bin/env bash
# Download the Ubuntu 24.04 cloud image, verify its checksum, and install it.
# Usage: sudo scripts/get-image.sh [target-dir]     (default: /data/images)
set -euo pipefail

dir=${1:-/data/images}
base=https://cloud-images.ubuntu.com/releases/noble/release
file=ubuntu-24.04-server-cloudimg-amd64.img
target=$dir/ubuntu-24.04.img

if [ -e "$target" ]; then
  echo "$target already exists. Running VMs may depend on it, so it is left alone." >&2
  exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"

curl -fL --retry 3 -O "$base/$file"
curl -fsSL --retry 3 "$base/SHA256SUMS" | grep " \*$file\$" | sha256sum -c -

install -m 644 "$file" "$target"
echo "Installed $target"
