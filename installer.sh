#!/usr/bin/env bash
# Prépare la pile après un « git clone » : récupère le code d'Unmute à la version testée, applique nos
# correctifs et crée le certificat HTTPS local. Ne construit et ne démarre rien.
# Usage : ./installer.sh [adresse_ip]     (adresse par défaut : celle de la machine)
#         ./installer.sh --sources        (code d'Unmute seulement, sans recréer le certificat)
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
UNMUTE_COMMIT=e348e567c7020d40020412024f7aa03c38a3bc3e

# Met unmute-src à la version visée, avec nos correctifs. Sans effet s'il y est déjà.
# Les fichiers suivis par git y sont remis à neuf : toute modification doit passer par patches/.
if [[ ! -d unmute-src/.git ]]; then
  git clone https://github.com/kyutai-labs/unmute.git unmute-src
fi
ETAT="$UNMUTE_COMMIT $(cat patches/*.patch | sha256sum | cut -d' ' -f1)"
if [[ "$(cat unmute-src/.git/etat-gb10 2>/dev/null)" != "$ETAT" ]]; then
  git -C unmute-src cat-file -e "$UNMUTE_COMMIT^{commit}" 2>/dev/null || git -C unmute-src fetch -q origin
  git -C unmute-src checkout -q -f "$UNMUTE_COMMIT"
  # Fichiers ajoutés par une version précédente des correctifs (sinon « git apply » refuse de les recréer).
  git -C unmute-src clean -q -fd unmute
  for p in patches/*.patch; do
    git -C unmute-src apply "../$p"
    echo "Correctif appliqué : $p"
  done
  echo "$ETAT" > unmute-src/.git/etat-gb10
else
  echo "unmute-src : déjà à la version visée, correctifs en place."
fi

# Appelé par mettre-a-jour.sh : on ne touche ni au certificat ni au reste.
[[ "${1:-}" == "--sources" ]] && exit 0

mkdir -p volumes
./certs/generer-certificats.sh "$@"

cat <<'FIN'

Prêt. Étapes suivantes :
  1. (facultatif) cp .env.example .env   puis adapter le LLM et le port
  2. ./construire.sh                     construit les 3 images (environ 40 min la première fois)
  3. docker compose up -d                1er démarrage : téléchargement des modèles et des voix (~6 Go)
  4. ouvrir https://<adresse>:8443 et installer certs/ca-gb10.crt sur le poste client (voir README)
FIN
