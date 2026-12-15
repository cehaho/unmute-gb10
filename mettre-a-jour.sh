#!/usr/bin/env bash
# Met la pile à jour à partir du dépôt : récupère, reconstruit, redémarre, attend, teste.
# S'arrête à la première erreur. Interrompt une conversation en cours.
# Usage : ./mettre-a-jour.sh            Journal : ~/unmute/mise-a-jour-<date>.log
# Réglage : UNMUTE_MARGE_GIB (défaut 10) = mémoire à laisser libre pour le système une fois la pile chargée.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
mkdir -p ~/unmute
LOG=~/unmute/mise-a-jour-$(date +%Y%m%d-%H%M%S).log
exec > >(tee "$LOG") 2>&1
etape() { echo; echo "== $* =="; }
BESOIN_PILE_GIB=10                      # STT ~2,5 Go + TTS ~7 Go
MARGE_GIB="${UNMUTE_MARGE_GIB:-10}"

etape "1/6 Récupération du dépôt"
AVANT=$(git rev-parse --short HEAD)
git pull --ff-only
echo "Dépôt : $AVANT -> $(git rev-parse --short HEAD)"

etape "2/6 Code d'Unmute et correctifs"
./installer.sh --sources

etape "3/6 Construction des images"
./construire.sh

etape "4/6 Mémoire"
DISPO=$(awk '/MemAvailable/ {printf "%d", $2/1048576}' /proc/meminfo)
# Ce que STT et TTS occupent déjà sera rendu s'ils sont recréés.
if [[ -n "$(docker compose ps -q stt tts 2>/dev/null)" ]]; then NECESSAIRE=$MARGE_GIB; else NECESSAIRE=$((BESOIN_PILE_GIB + MARGE_GIB)); fi
echo "Disponible : ${DISPO} Gio — nécessaire : ${NECESSAIRE} Gio"
if (( DISPO < NECESSAIRE )); then
  echo "ARRÊT : mémoire insuffisante, rien n'a été redémarré. Libérer de la mémoire puis relancer."
  exit 1
fi

etape "5/6 Démarrage"
docker compose up -d
echo "Attente des services (jusqu'à 60 min si les modèles sont à télécharger)..."
for _ in $(seq 1 720); do
  ETATS=$(docker compose ps -a --format '{{.Service}}={{.State}}/{{.Health}}' | tr '\n' ' ')
  case "$ETATS" in
    *unhealthy*|*exited*|*dead*|*restarting*) echo "ARRÊT : un service est en échec : $ETATS"; exit 1 ;;
    *starting*) sleep 5 ;;
    *) break ;;
  esac
done
echo "$ETATS"
case "$ETATS" in *starting*) echo "ARRÊT : services toujours en démarrage après 60 min."; exit 1 ;; esac

etape "6/6 Test de bout en bout"
if ./tests/tester.sh; then
  echo; echo "MISE À JOUR RÉUSSIE — journal : $LOG"
else
  echo; echo "TEST EN ÉCHEC : la pile tourne mais le test n'a pas réussi — voir ~/unmute/test-*.log"
  exit 1
fi
