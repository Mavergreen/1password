#!/bin/sh
# platform: host-agnostic -- shipyard's stevedore seams assemble the pkg, on a Mac or Linux
#   usage: build_pkg.sh <version> <out.pkg>
#          The 1Password preset: op (1Password's own CLI, through Porthole) and the preset conf in the
#          product's tree. Its postinstall asks
#          the installed Porthole to materialize "Linux 1Password.app", which the manifest declares
#          as generated so uninstall removes it. The browsers' machine-wide native-messaging manifest
#          names the bridge in the tree, so the 1Password extension reaches the app with no setup.
#          UPD_APP, when set, is the Sparkle updater (build/build-updater.sh) to stage with its daily check.
set -eu
VERSION=$1; OUT=$2
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
# Arguments first: a refusal must not depend on locating shipyard, which runs cmake.
if [ -n "${UPD_APP:-}" ] && [ ! -d "$UPD_APP" ]; then
  echo "build_pkg: UPD_APP set but no updater .app at $UPD_APP" >&2; exit 1
fi
. "$REPO/build/msc.sh"

ROOT="" SCR="" COMPONENT_DIR=""
trap 'rm -rf "$ROOT" "$SCR" "$COMPONENT_DIR"' EXIT
ROOT=$(mktemp -d "${TMPDIR:-/tmp}/1pm-preset.XXXXXX")
T="$ROOT/usr/local/mavergreen/1password"
install -d "$T/bin" "$T/libexec" "$T/share/porthole/presets"
install -m 0644 "$REPO/1password.conf"      "$T/share/porthole/presets/1password.conf"
# The release's version is part of the app's recipe: installing a release rebuilds the Linux app.
printf 'APP_VERSION=%s\n' "$VERSION" >> "$T/share/porthole/presets/1password.conf"
install -m 0644 "$REPO/1password.menu.json" "$T/share/porthole/presets/1password.menu.json"
cp -R "$REPO/1password.assets" "$T/share/porthole/presets/1password.assets"
install -m 0755 "$REPO/bin/op"              "$T/bin/op"
install -m 0755 "$HERE/op-browser-bridge"   "$T/libexec/op-browser-bridge"
# 1Password's browser allowlist template; the postinstall puts it at /etc/1password/ only if absent.
install -d "$T/share/1password"
install -m 0644 "$HERE/custom_allowed_browsers" "$T/share/1password/custom_allowed_browsers"
# The browsers we pre-seed, read by the preset's browser host beside the user's own list.
install -m 0644 "$HERE/preseeded_browsers" "$T/share/1password/preseeded_browsers"
NMH="$ROOT/Library/Application Support/Mozilla/NativeMessagingHosts"
install -d "$NMH"
install -m 0644 "$HERE/com.1password.1password.json" "$NMH/com.1password.1password.json"

SCR=$(mktemp -d "${TMPDIR:-/tmp}/1pm-scripts.XXXXXX")
set -- --stage "$ROOT" --product 1password --name "1Password for Mavericks" \
  --version "$VERSION" --generated "Applications/Linux 1Password.app" \
  --requires 'porthole>=20261205.2' --postinstall-hook "$HERE/postinstall-hook.sh" \
  --scripts-out "$SCR"
# The Sparkle updater (build/build-updater.sh), and its daily check: releases reach installed Macs.
if [ -n "${UPD_APP:-}" ]; then
  set -- "$@" --updater-app "$UPD_APP"
fi
sh "$SHIPYARD/stage_product.sh" "$@"

COMPONENT_DIR=$(mktemp -d "${TMPDIR:-/tmp}/1pm-pkg.XXXXXX")
sh "$SHIPYARD/build_component_pkg.sh" --root "$ROOT" --identifier dev.mavergreen.1password --version "$VERSION" \
  --install-location / --scripts "$SCR" --out "$COMPONENT_DIR/mavericks-1password-component.pkg" >&2

mkdir -p "$(dirname "$OUT")"
sh "$SHIPYARD/set_install_floor.sh" --identifier dev.mavergreen.1password --title "1Password for Mavericks" \
  --component "$COMPONENT_DIR/mavericks-1password-component.pkg" --out "$OUT" --require-scripts >&2

echo "Built $OUT"
