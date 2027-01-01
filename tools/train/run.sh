#!/bin/bash
# Trains the motor net: run.sh <rounds> [processes] [bodies in each] [learning rate] [help] [strength of the weak] [explore]. Needs GODOT and rustc.
set -e
cd "$(dirname "$0")/../.."
mkdir -p build/train
rustc -O -C target-cpu=native tools/train/main.rs -o build/train/trainer.exe
PORT=47811
build/train/trainer.exe $PORT "${2:-13}" "$1" build/train/motor.json build/train/keep.bin ${4:-3e-4} $7 > build/train/log.txt 2>&1 &
TRAINER=$!
sleep 1
for i in $(seq "${2:-13}"); do
	"$GODOT" --headless --fixed-fps 30 --path . -s tools/train/practice.gd -- $PORT "${3:-16}" $((i + RANDOM)) "${5:-0.8}" "${6:-0.72}" > "build/train/p$i.txt" 2>&1 &
done
wait $TRAINER
