#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
#
# Install the zephyr local manifest and Lunaris OTA metadata into a source
# checkout. Run this before `repo sync`, then run apply.sh after it.
#
# Usage: ./bootstrap.sh [checkout-root]

set -eu

root="${1:-${ANDROID_BUILD_TOP:-$PWD}}"
repo_root="$(cd "$(dirname "$0")" && pwd)"

if [ ! -d "$root/build/make" ]; then
    echo "$root does not look like a ROM checkout (no build/make)" >&2
    exit 1
fi

mkdir -p "$root/.repo/local_manifests"
install -m 0644 "$repo_root/manifest/zephyr.xml" \
    "$root/.repo/local_manifests/zephyr.xml"

mkdir -p "$root/vendor/OTA/builds"
install -m 0644 "$repo_root/overlays/vendor/OTA/builds/zephyr.json" \
    "$root/vendor/OTA/builds/zephyr.json"

echo "installed .repo/local_manifests/zephyr.xml"
echo "installed vendor/OTA/builds/zephyr.json"
echo
echo "next:"
echo "  cd $root"
echo "  repo sync -c -j8 --force-sync"
echo "  $repo_root/apply.sh $root"
