# unmute-gb10

[Unmute](https://github.com/kyutai-labs/unmute) de Kyutai (conversation vocale avec un LLM texte) sur **NVIDIA DGX Spark / Dell Pro Max GB10** : ARM64, GPU sm_121, CUDA 13. En français, branché sur un LLM local compatible OpenAI.

*Unmute (Kyutai speech-to-text + text-to-speech around any text LLM) packaged for the NVIDIA DGX Spark / GB10 (aarch64, CUDA 13). Upstream only supports x86_64. Documentation in French.*

Kyutai ne prend pas en charge l'ARM64 ([unmute#162](https://github.com/kyutai-labs/unmute/issues/162)). Ce dépôt contient ce qu'il faut pour le faire tourner quand même : Dockerfiles adaptés, compose, HTTPS local pour le micro, voix françaises.

## État

Testé sur **une seule machine** (Dell Pro Max GB10, DGX OS 7, pilote 580, décembre 2026) : conversation en français fonctionnelle. Premier son environ 750 ms après le premier mot de la réponse. Aucune garantie ailleurs.

| Service | Rôle | Mémoire GPU mesurée |
|---|---|---|
| `stt` | `kyutai/stt-1b-en_fr` (moshi-server) | 2,5 Go |
| `tts` | `kyutai/tts-1.6b-en_fr` (moshi-server + torch) | 7,1 Go |
| `backend` | orchestration STT → LLM → TTS | – |
| `frontend` | interface web | – |
| `traefik` | HTTPS, port 8443 | – |

Le LLM n'est **pas** dans la pile : il faut un serveur compatible OpenAI déjà en service (vLLM, llama.cpp, Ollama...).

## Prérequis

- DGX Spark / GB10 avec Docker et le NVIDIA Container Toolkit (fournis par DGX OS).
- Environ 12 Go de mémoire libre en plus du LLM, 40 Go de disque.
- Un LLM accessible en HTTP depuis la machine.

## Installation

```bash
git clone https://github.com/cehaho/unmute-gb10.git
cd unmute-gb10
./installer.sh              # clone Unmute à la version testée, applique le correctif, crée le certificat
cp .env.example .env        # facultatif : URL et nom du LLM, port
./construire.sh             # construit les 3 images (environ 40 min)
docker compose up -d        # 1er démarrage : ~6 Go de modèles et de voix à télécharger
```

Avec [Dockge](https://github.com/louislam/dockge), cloner dans le dossier des piles (par exemple `/opt/stacks/unmute`) : la pile y apparaît.

Vérification : `tests/tester.sh` synthétise un échantillon de chaque voix puis joue une courte conversation.

## Mise à jour

```bash
./mettre-a-jour.sh
```

Le script récupère le dépôt, remet le code d'Unmute à la version visée avec le correctif, reconstruit les images, redémarre les services modifiés, attend qu'ils soient sains et lance le test. Il s'arrête à la première erreur et refuse de démarrer si la mémoire disponible est insuffisante. Il interrompt une conversation en cours.

Il applique les versions figées dans ce dépôt. Monter la version d'Unmute, de moshi ou de CUDA reste une modification du dépôt, à tester : le portage ARM64 n'est pas garanti d'une version à l'autre.

## Micro et HTTPS

Les navigateurs n'autorisent le micro qu'en HTTPS. `installer.sh` crée une autorité de certification locale, limitée à la machine et à son réseau /24, et un certificat pour Traefik.

Sur chaque poste client, une seule fois :

1. Ouvrir `https://<adresse>:8443` et passer l'avertissement.
2. Télécharger `https://<adresse>:8443/ca-gb10.crt`.
3. L'installer comme autorité racine de confiance (Windows : double-clic, magasin « Autorités de certification racines de confiance » ; Firefox et dérivés : Paramètres → Certificats → Autorités → Importer).
4. Redémarrer le navigateur.

Renouvellement : `certs/generer-certificats.sh` puis redémarrer `traefik`. L'autorité est conservée, rien à refaire sur les postes.

## Réglages

| Quoi | Où |
|---|---|
| LLM (URL, modèle), port | `.env` (voir `.env.example`) |
| Raisonnement du LLM | `UNMUTE_LLM_REASONING_EFFORT` dans `.env` : envoyé en `reasoning_effort` aux seules requêtes d'Unmute (`none` par défaut ; vide pour ne rien envoyer) |
| Fin de tour (Smart Turn) | `UNMUTE_SMART_TURN_MODEL`, `_SEUIL`, `_ATTENTE_MAX` dans `.env` ; `UNMUTE_SMART_TURN_MODEL=` pour le désactiver (redémarrer `backend`) |
| Vidange du STT en fin de tour | `UNMUTE_STT_VIDANGE_LONGUE` dans `.env` (1,6 s par défaut ; vide = 0,5 s comme l'amont ; redémarrer `backend`) |
| Personnages, consignes, voix proposées | `voices.yaml` (redémarrer `backend`) |
| Débit de parole | `padding_bonus` dans `config/tts.toml` : négatif = plus rapide (redémarrer `tts`) |
| Dossiers de voix téléchargés | `KYUTAI_VOICE_PATTERNS` dans `compose.yaml` |
| Conversations simultanées | `batch_size` de `stt.toml` (1 par défaut) et de `config/tts.toml` (2) |

## Ce qui diffère de l'amont

- **moshi-server** (`moshi-server-arm64/`) : base CUDA 13, compilation depuis les sources avec candle 0.9.2 (la 0.9.1 ne connaît pas CUDA 13), cible sm_121, options ARM `fp16`/`fhm`, torch 2.9.1+cu130, `sphn` compilé sur place, `xformers` retiré.
- **backend** (`backend-arm64/`) : `uv` récent, compilation de `sphn`, `onnxruntime` et modèle Smart Turn v3.2 (8,7 Mo, CPU).
- **frontend** (`frontend-arm64/`) : Node 26.
- **Code d'Unmute** : trois correctifs dans `patches/`, appliqués dans l'ordre alphabétique.
  - `vidange-stt.patch` : le STT ne sort le dernier mot que 0,9 à 1,6 s après la fin de la parole, alors que l'amont ne vidange que 0,5 s ; la réponse démarrait donc sur une question tronquée, puis était interrompue par ce mot. La vidange passe à 1,6 s quand le dernier mot reçu ne termine pas une phrase, et s'arrête dès qu'un mot avec ponctuation finale arrive. Coût mesuré : vidange de 180 à 330 ms au lieu de 160.
  - `coupure-raisonnement.patch` : variable `KYUTAI_LLM_REASONING_EFFORT`.
  - `smart-turn.patch` : quand le STT annonce une pause, [Smart Turn](https://github.com/pipecat-ai/smart-turn) juge les 8 dernières secondes du micro ; si la phrase semble inachevée, Unmute attend (3 s au plus) au lieu de répondre. Expérimental : sur des voix de synthèse, il a évité une réponse prématurée sur une hésitation sur trois, et retardé de 3 s une réponse sur neuf.
- **Voix** : `telecharger_voix.py` ne récupère que les dossiers autorisés et respecte la limite de requêtes anonymes de Hugging Face.
- **Pas de clonage de voix** : le modèle correspondant de Kyutai n'est pas public.

## Licences

Les fichiers de ce dépôt sont sous licence MIT. Unmute et moshi-server (Kyutai) : MIT / Apache-2.0. Modèles STT et TTS : CC BY 4.0. Smart Turn : BSD-2-Clause.

**Voix** : par défaut seuls `cml-tts/fr/` (CC BY 4.0), `vctk/` (CC BY 4.0) et `voice-donations/` (CC0) sont téléchargés. Les dossiers `expresso/` et `ears/` du dépôt de voix de Kyutai sont réservés à un usage non commercial : ne les ajoutez pas pour un usage professionnel.

Détail et mentions dans [CREDITS](CREDITS). Merci à Kyutai, et à fcollonval pour son [portage Jetson Thor](https://github.com/webscit/unmute/tree/ft/jetson-thor) dont la recette de compilation est inspirée.
