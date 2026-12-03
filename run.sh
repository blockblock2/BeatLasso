#!/bin/sh
# Compile BeatLasso once (and again after updates), then run it.
cd "$(dirname "$0")" || exit 1
if [ ! -x BeatLasso ] || [ beatlasso.swift -nt BeatLasso ]; then
  echo "Building BeatLasso… (only on the first run or after an update, ~30 seconds)"
  swiftc -O beatlasso.swift -o BeatLasso || { echo "Build failed. Copy the error above and send it over."; exit 1; }
fi
exec ./BeatLasso "$@"
