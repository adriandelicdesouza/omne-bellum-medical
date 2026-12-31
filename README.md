# Omne Bellum: medical system

A detailed simulation of a wounded body, built as its own system for [Omne Bellum](https://github.com/adriandelicdesouza/omne-bellum).
The design is in [SPEC.md](SPEC.md).

## Where it stands

Steps **M0** and **M1**: the test bench, wound kinds, blood loss, death, the three realism levels, and bandage,
tourniquet and packing. Surgery has a first version (`S`): clamp and suture, draw out the
bullet, set bones, repair lung, liver and gut. Breath, drugs, pulse and pressure are M2. The game does not use the addon yet (M4).

## Run it

Open the folder in Godot 4.8 and press F5.

| Key | Does |
|---|---|
| Left click | Shoots him from where you look |
| Right drag, wheel | Walks round him, nearer and further |
| `W`, `D` | Weapon, distance of the gun |
| `X` | Inside view: organs, what was struck, the bullet's track |
| `1` `2` `3` | Standing, kneeling, lying |
| `B`, `T`, `K` | Bandage, tourniquet, pack |
| `M`, `L` | Treat as a medic or a rifleman; realism level |
| `Space`, `F` | Stop time; run it faster |
| `S` | Surgery: the instrument keys are listed on screen, `N` gives anaesthetic |
| `C` | Clears his wounds |

Tests: `godot --headless --import`, then `godot --headless -s tests/run_tests.gd`.

## Layout

| Folder | Holds |
|---|---|
| `addons/omne_medical/` | The system. This is the part the game takes in |
| `bench/` | The test bench, and `stubs/` for parts of the game it does not need |
| `scripts/`, `shaders/`, `assets/`, `schemas/` | Copies of game files, at the same paths. Do not edit them here: run `tools/sync_from_game.sh` |

## Releases

Raise `config/version` in `project.godot`, add `docs/releases/v<version>.md` and push to `main`. The workflow
tests, builds for Windows on Arm and publishes.
