#!/usr/bin/env bash
# Construit les images de la pile unmute. Usage : ./construire.sh [service...]   (défaut : toutes)
# Journal complet : ~/unmute/construire-<date>.log. Code de sortie : celui de docker compose build.
set -uo pipefail
cd "$(dirname "$(readlink -f "$0")")"
mkdir -p ~/unmute
LOG=~/unmute/construire-$(date +%Y%m%d-%H%M%S)-$$.log
echo "Journal : $LOG"
docker compose build --progress plain "$@" 2>&1 | tee "$LOG" | { grep --line-buffered -E '^#[0-9]+ (\[|DONE|ERROR|CACHED)' || true; }
rc=${PIPESTATUS[0]}
if [[ $rc -eq 0 ]]; then echo "CONSTRUCTION OK : $*"; else echo "CONSTRUCTION EN ÉCHEC (code $rc) : $* — voir $LOG"; fi
exit "$rc"
