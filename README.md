# Omne Bellum: medical system

A detailed simulation of a wounded body, built as its own system for [Omne Bellum](https://github.com/adriandelicdesouza/omne-bellum).
The design is in [SPEC.md](SPEC.md).

## Where it stands

Step **M0**: the project, the start of the addon and the test bench. You can shoot a casualty with any of the game's
weapons and see which parts, bones, organs and vessels the bullet reached. Nobody bleeds or is treated yet (M1).

## Run it

Open the folder in Godot 4.8 and press F5.

| Key | Does |
|---|---|
| Left click | Shoots him from where you look |
| Right drag, wheel | Walks round him, nearer and further |
| `W`, `D` | Weapon, distance of the gun |
| `X` | Inside view: organs, what was struck, the bullet's track |
| `1` `2` `3` | Standing, kneeling, lying |
| `C` | Clears his wounds |

Tests: `godot --headless --import`, then `godot --headless -s tests/run_tests.gd`.

## Layout

| Folder | Holds |
|---|---|
| `addons/omne_medical/` | The system. This is the part the game takes in |
| `bench/` | The test bench, and `stubs/` for parts of the game it does not need |
| `scripts/`, `shaders/`, `assets/`, `schemas/` | Copies of game files, at the same paths. Do not edit them here: run `tools/sync_from_game.sh` |
