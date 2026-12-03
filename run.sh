#!/bin/sh
# Compile NCS Drop once (and again after updates), then run it.
cd "$(dirname "$0")" || exit 1
if [ ! -x NCSDrop ] || [ ncsdrop.swift -nt NCSDrop ]; then
  echo "Building NCS Drop… (only on the first run or after an update, ~30 seconds)"
  swiftc -O ncsdrop.swift -o NCSDrop || { echo "Build failed. Copy the error above and send it over."; exit 1; }
fi
exec ./NCSDrop "$@"
