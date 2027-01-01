#!/bin/sh
# sh tools/build.sh - after a change in game/: builds and signs the game (needs `rive login`) and packs it for the page
cd "$(dirname "$0")/.." && (cd game && rive . --publish) && gzip -9 -n -c game/build/cycle-rush-online.riv > cycle-rush-online.riv.gz
