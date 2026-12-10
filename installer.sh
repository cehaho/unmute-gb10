#!/usr/bin/env bash
# Prépare la pile après un « git clone » : récupère le code d'Unmute à la version testée, applique nos
# correctifs et crée le certificat HTTPS local. Ne construit et ne démarre rien.
# Usage : ./installer.sh [adresse_ip]     (adresse par défaut : celle de la machine)
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
UNMUTE_COMMIT=e348e567c7020d40020412024f7aa03c38a3bc3e

if [[ ! -d unmute-src/.git ]]; then
  git clone https://github.com/kyutai-labs/unmute.git unmute-src
  git -C unmute-src checkout -q "$UNMUTE_COMMIT"
  for p in patches/*.patch; do
    git -C unmute-src apply "../$p"
    echo "Correctif appliqué : $p"
  done
else
  echo "unmute-src existe déjà : laissé tel quel."
fi

mkdir -p volumes
./certs/generer-certificats.sh "$@"

cat <<'FIN'

Prêt. Étapes suivantes :
  1. (facultatif) cp .env.example .env   puis adapter le LLM et le port
  2. ./construire.sh                     construit les 3 images (20 à 40 min la première fois)
  3. docker compose up -d                1er démarrage : téléchargement des modèles et des voix (~6 Go)
  4. ouvrir https://<adresse>:8443 et installer certs/ca-gb10.crt sur le poste client (voir README)
FIN
