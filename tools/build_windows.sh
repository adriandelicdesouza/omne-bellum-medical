#!/usr/bin/env bash
# Builds the Windows zips, x86_64 and Arm: tools/build_windows.sh <version> <output folder>
# Needs GODOT_BIN and the matching export templates. Works on a copy, so the checkout is left alone.
set -euo pipefail

VERSION="$1"
mkdir -p "$2"
OUT="$(cd "$2" && pwd)"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"
TEMPLATES="${GODOT_TEMPLATES:-$HOME/.local/share/godot/export_templates/4.8.stable}"
NAME=OmneBellumMedical
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Godot can exit 0 after an error, so its output is checked too.
run_godot() {
  timeout 600 "$GODOT_BIN" --headless "$@" 2>&1 | tee "$WORK/godot.log"
  if grep -qE "^(SCRIPT )?ERROR" "$WORK/godot.log"; then
    echo "Godot reported errors" >&2
    exit 1
  fi
}

git -C "$REPO_ROOT" archive --prefix=src/ HEAD | tar -x -C "$WORK"
SRC="$WORK/src"
run_godot --import --path "$SRC"
run_godot --fixed-fps 120 --path "$SRC" -s res://tests/run_tests.gd
run_godot --path "$SRC" --script res://tools/engine_license.gd -- "$WORK/GODOT-LICENSE.txt"

# One zip for ordinary PCs and one for Windows on Arm.
for ARCH in x86_64 arm64; do
  PRESET=Windows
  [ "$ARCH" = x86_64 ] && PRESET="Windows x86_64"
  rm -rf "$WORK/out" "$WORK/smoke"
  BUILD="$WORK/out/$NAME"
  mkdir -p "$BUILD"
  run_godot --path "$SRC" --export-release "$PRESET" "$BUILD/$NAME.exe"
  test -s "$BUILD/$NAME.exe"
  test -s "$BUILD/$NAME.pck"
  cp "$SRC/THIRD-PARTY-NOTICES.md" "$WORK/GODOT-LICENSE.txt" "$BUILD/"

  # The game data is the same on every system, so start it here with the Linux template.
  mkdir "$WORK/smoke"
  cp "$TEMPLATES/linux_release.x86_64" "$WORK/smoke/$NAME"
  chmod +x "$WORK/smoke/$NAME"
  cp "$BUILD/$NAME.pck" "$WORK/smoke/"
  timeout 120 "$WORK/smoke/$NAME" --headless --quit-after 300 2>&1 | tee "$WORK/smoke.log"
  if grep -qE "^(SCRIPT )?ERROR" "$WORK/smoke.log"; then
    echo "The exported bench reported errors" >&2
    exit 1
  fi

  ZIP="$OUT/$NAME-v$VERSION-windows-$ARCH.zip"
  rm -f "$ZIP"
  (cd "$WORK/out" && zip -qr "$ZIP" "$NAME")
  echo "Built $ZIP"
done
