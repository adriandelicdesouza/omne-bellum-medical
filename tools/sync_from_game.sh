#!/usr/bin/env bash
# Copies the game files the test bench draws and shoots with, at the same res:// paths.
# Use: tools/sync_from_game.sh /path/to/omne-bellum
set -euo pipefail
game="$1"
root="$(cd "$(dirname "$0")/.." && pwd)"
files=(
  scripts/core/body_model.gd scripts/core/hit_body.gd scripts/core/small_arms.gd
  scripts/world/soldier_view.gd scripts/world/mesh_kit.gd scripts/world/baked_model.gd
  scripts/world/arm_meshes.gd scripts/world/weapon_meshes.gd scripts/world/weapon_model.gd scripts/world/ragdoll.gd
  shaders/props.gdshader shaders/props.gdshaderinc shaders/weapon.gdshader
  assets/models/soldier.res assets/weapons/assault_rifle.res
  assets/surfaces/withered_grass_d.jpg assets/surfaces/withered_grass_n.jpg
  assets/surfaces/withered_grass_d.jpg.import assets/surfaces/withered_grass_n.jpg.import
  schemas/small_arms/arms.json
)
for f in "${files[@]}"; do
  mkdir -p "$root/$(dirname "$f")"
  cp "$game/$f" "$root/$f"
done
git -C "$game" rev-parse --short HEAD > "$root/bench/game_version.txt"
