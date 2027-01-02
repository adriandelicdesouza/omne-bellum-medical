# Omne Bellum: medical system

A detailed simulation of a wounded body, built as its own system for [Omne Bellum](https://github.com/adriandelicdesouza/omne-bellum).
The design is in [SPEC.md](SPEC.md).

## Where it stands

Version 2.0.1: wounds tracked layer by layer through a body built over the skeleton; blunt trauma; armour by era;
a body with weight that falls, and gets up by its own will, balance and strength, with movements a small neural net
learned by practice ([docs/getting_up.md](docs/getting_up.md)); a simulated circulation across arterial, venous and
microvascular compartments with cardiac tamponade, tension pneumothorax, arrhythmias, arrest and CPR
([docs/physiology.md](docs/physiology.md)); a patient monitor and live debug inspector (`F3` or `Debug`); treatment and
surgery done with the mouse. The game does not use the addon yet.

## Run it

Open the folder in Godot 4.8 and press F5. Pick what is in your hand from the bar at the bottom and click on him.

| In hand | Click |
|---|---|
| Rifle | Shoots him from where you look |
| Check | A wound, to hear what it is |
| Bandage, Tourniquet, Pack, Chest seal | The wound to treat |
| Decompress, CPR | His chest, to relieve pressure (medic) or give chest compressions |
| Morphine, Plasma | Him. A second dose of morphine too soon stops his breathing for a while, a third kills |
| Surgery | A wound, to open it close up. Take an instrument from the tray and use it on the wound |
| Blunt blow | Him. The force is picked in the second row, as is the armour he wears |
| Blood, Debug (buttons) | Toggle blood/gore or the live physiological debug inspector (`F3`) |

Right drag walks round him, the wheel goes nearer and further, Space stops time.

Tests: `godot --headless --import`, then `godot --headless --fixed-fps 120 -s tests/run_tests.gd`.

## Layout

| Folder | Holds |
|---|---|
| `addons/omne_medical/` | The system. This is the part the game takes in |
| `bench/` | The test bench, and `stubs/` for parts of the game it does not need |
| `scripts/`, `shaders/`, `assets/`, `schemas/` | Copies of game files, at the same paths. Do not edit them here: run `tools/sync_from_game.sh` |

## Releases

Raise `config/version` in `project.godot`, add `docs/releases/v<version>.md` and push to `main`. The workflow
tests, builds for Windows (x86_64 and Arm) and publishes.
