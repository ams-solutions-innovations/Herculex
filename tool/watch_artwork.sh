#!/bin/sh
# Rebuilds the watch's copy of the exercise pictures from the phone's, at watch size.
# Run after adding artwork: tool/watch_artwork.sh
set -e
cd "$(dirname "$0")/.."
out=ios/HerculexWatch/ExerciseArtwork
rm -rf "$out"
mkdir -p "$out"
for picture in assets/images/exercises/*.webp; do
  name="$(basename "$picture" .webp)"
  sips -s format jpeg -s formatOptions 70 -Z 96 "$picture" --out "$out/$name.jpg" >/dev/null
done
echo "$(ls "$out" | wc -l | tr -d ' ') pictures, $(du -sh "$out" | cut -f1)"
