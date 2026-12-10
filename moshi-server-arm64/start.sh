#!/bin/bash
# Lance moshi-server (déjà compilé dans l'image). Arguments : ceux du compose (worker --config ...).
set -e
# libpython de l'environnement uv, nécessaire au binaire Rust (pyo3).
export LD_LIBRARY_PATH="$(python3 -c 'import sysconfig; print(sysconfig.get_config_var("LIBDIR"))'):${LD_LIBRARY_PATH:-}"
# Les modèles Kyutai utilisés sont publics : jeton Hugging Face facultatif.
if [ -n "${HUGGING_FACE_HUB_TOKEN:-}" ]; then export HF_TOKEN="$HUGGING_FACE_HUB_TOKEN"; fi
# Service tts : télécharge dans /voices uniquement les voix autorisées (voir telecharger_voix.py).
if [ -n "${KYUTAI_VOICE_PATTERNS:-}" ]; then
  HF_HUB_DISABLE_XET=1 python3 /app/telecharger_voix.py
fi
exec /root/.cargo/bin/moshi-server "$@"
