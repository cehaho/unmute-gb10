"""Télécharge dans /voices les voix autorisées de kyutai/tts-voices (service tts).

Motifs autorisés : variable KYUTAI_VOICE_PATTERNS (séparés par des virgules).
Sans compte, Hugging Face accepte 500 requêtes par 5 minutes et par adresse IP : on ne demande que les
fichiers manquants, un toutes les 2 secondes, pour laisser de la marge au téléchargement du modèle.
Avec un jeton (HF_TOKEN), pas d'attente. En cas d'échec, le TTS démarre avec les voix déjà présentes.
"""
import fnmatch
import os
import sys
import time
from pathlib import Path

import huggingface_hub

DEPOT = "kyutai/tts-voices"
DOSSIER = Path("/voices")
motifs = [m.strip() for m in os.environ["KYUTAI_VOICE_PATTERNS"].split(",") if m.strip()]
pause = 0.1 if os.environ.get("HF_TOKEN") else 2.0


def presentes() -> int:
    return sum(1 for _ in DOSSIER.glob("**/*.safetensors"))


try:
    tous = huggingface_hub.list_repo_files(DEPOT)
    voulus = [f for f in tous if any(fnmatch.fnmatch(f, m) for m in motifs)]
    manquants = [f for f in voulus if not (DOSSIER / f).is_file()]
    print(f"Voix : {len(voulus)} autorisées {motifs}, {len(manquants)} à télécharger.", flush=True)
    for i, f in enumerate(manquants, 1):
        huggingface_hub.hf_hub_download(DEPOT, f, local_dir=DOSSIER)
        if i % 50 == 0:
            print(f"Voix : {i}/{len(manquants)}", flush=True)
        time.sleep(pause)
    print(f"Voix : complet ({presentes()} fichiers).", flush=True)
except Exception as e:  # réseau, limite 429...
    n = presentes()
    print(f"Voix : téléchargement INCOMPLET ({type(e).__name__}: {str(e)[:200]})", flush=True)
    if n == 0:
        sys.exit("Voix : aucune voix disponible, arrêt.")
    print(f"Voix : démarrage avec les {n} voix présentes ; le reste au prochain démarrage.", flush=True)
