#!/usr/bin/env bash
# Certificat HTTPS local pour Unmute sur la GB10.
#  - 1re fois : crée une autorité locale (ca-gb10.crt, 10 ans) limitée à cette machine et à son réseau local (/24).
#  - À chaque lancement : (re)crée le certificat du serveur (gb10.crt, 825 jours) signé par cette autorité.
# L'autorité n'est jamais recréée si elle existe : rien à réinstaller sur le PC après un renouvellement.
# Après renouvellement : redémarrer le service traefik de la pile.
# Usage : ./generer-certificats.sh [adresse_ip]   (défaut : adresse principale de la machine)
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
IP="${1:-$(ip -4 route get 1.1.1.1 | sed -n 's/.* src \([0-9.]*\).*/\1/p')}"
[[ "$IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "ERREUR : adresse IP introuvable, la donner en argument." >&2; exit 1; }
RESEAU="${IP%.*}.0"
NOM="$(hostname)"
umask 077
if [[ ! -f ca-gb10.key || ! -f ca-gb10.crt ]]; then
  openssl req -x509 -newkey rsa:3072 -nodes -days 3650 -keyout ca-gb10.key -out ca-gb10.crt \
    -subj "/CN=Autorite locale GB10 (Unmute)" \
    -addext "basicConstraints=critical,CA:TRUE,pathlen:0" \
    -addext "keyUsage=critical,keyCertSign,cRLSign" \
    -addext "nameConstraints=critical,permitted;IP:$RESEAU/255.255.255.0,permitted;IP:127.0.0.1/255.255.255.255,permitted;DNS:$NOM,permitted;DNS:$NOM.local,permitted;DNS:localhost"
  echo "Autorité locale créée : ca-gb10.crt"
fi
openssl req -newkey rsa:2048 -nodes -keyout gb10.key -out gb10.csr -subj "/CN=$IP" 2>/dev/null
openssl x509 -req -in gb10.csr -CA ca-gb10.crt -CAkey ca-gb10.key -CAcreateserial -days 825 -out gb10.crt \
  -extfile <(printf 'subjectAltName=IP:%s,IP:127.0.0.1,DNS:%s,DNS:%s.local,DNS:localhost\nbasicConstraints=CA:FALSE\nkeyUsage=critical,digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\n' "$IP" "$NOM" "$NOM") 2>/dev/null
rm -f gb10.csr
chmod 644 ca-gb10.crt gb10.crt
openssl verify -CAfile ca-gb10.crt gb10.crt
# Copie de l'autorité (partie publique seulement) dans le site, pour la télécharger depuis le PC.
install -m 644 ca-gb10.crt ../unmute-src/frontend/public/ca-gb10.crt
echo "OK : certificat serveur valable jusqu'au $(openssl x509 -in gb10.crt -noout -enddate | cut -d= -f2)"
