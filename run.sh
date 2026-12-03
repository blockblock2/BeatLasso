#!/bin/sh
# Compile Beatdrop once (and again after updates), then run it.
cd "$(dirname "$0")" || exit 1
if [ ! -x Beatdrop ] || [ beatdrop.swift -nt Beatdrop ]; then
  echo "Building Beatdrop… (only on the first run or after an update, ~30 seconds)"
  swiftc -O beatdrop.swift -o Beatdrop || { echo "Build failed. Copy the error above and send it over."; exit 1; }
fi
exec ./Beatdrop "$@"
