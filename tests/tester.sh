#!/usr/bin/env bash
# Test de bout en bout (voix françaises + une conversation STT -> Qwen4 -> TTS). La pile doit tourner.
# Usage : /opt/stacks/unmute/tests/tester.sh     Résultat : ~/unmute/test-<date>.log, échantillons dans tests/echantillons/
set -uo pipefail
cd "$(dirname "$(readlink -f "$0")")"
LOG=~/unmute/test-$(date +%Y%m%d-%H%M%S).log
docker exec -i unmute-backend-1 sh -c 'cat > /tmp/test_conversation.py && cd /app && timeout 300 uv run --no-dev python /tmp/test_conversation.py' < test_conversation.py > "$LOG" 2>&1
rc=$?
docker cp unmute-backend-1:/tmp/test-fr/. echantillons/ >/dev/null 2>&1
echo "Code de sortie : $rc — journal : $LOG"
exit $rc
