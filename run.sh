#!/bin/sh
# Compile BeatLasso once (and again after updates), then run it.
cd "$(dirname "$0")" || exit 1
# Apps opened from Spotlight or a DMG don't get your normal PATH, so add the usual places.
export PATH="/usr/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
if [ ! -x BeatLasso ] || [ beatlasso.swift -nt BeatLasso ]; then
  echo "Building BeatLasso… (only on the first run or after an update, ~30 seconds)"
  swiftc -O beatlasso.swift -o BeatLasso || { echo "Build failed. Copy the error above and send it over."; exit 1; }
fi
# Start BeatLasso on its own, so closing this Terminal window doesn't close it.
nohup ./BeatLasso "$@" >/dev/null 2>&1 &
echo "BeatLasso is open. You can close this window."
