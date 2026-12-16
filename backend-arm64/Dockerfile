# Backend d'Unmute pour ARM64. Contexte de construction : unmute-src/ (voir compose.yaml).
# Écarts avec unmute-src/Dockerfile (étape « prod ») :
#  - Rust et cmake pour compiler sphn (pas de paquet ARM64 sur PyPI), dans une étape de construction
#    séparée : l'image finale ne les contient pas ;
#  - libopus0 et ffmpeg, comme dans le portage Jetson Thor ;
#  - uv récent : le 0.6.17 de l'amont ne comprend pas « exclude-newer = "7 days" » de leur pyproject.toml
#    et refuse le fichier uv.lock.

# ---------- Étape 1 : construction ----------
FROM ghcr.io/astral-sh/uv:0.13.15-trixie AS construction
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential cmake pkg-config libssl-dev curl ca-certificates libopus-dev \
    && rm -rf /var/lib/apt/lists/*
RUN curl https://sh.rustup.rs -sSf | sh -s -- -y --profile minimal
ENV PATH="/root/.cargo/bin:$PATH"
# Voir moshi-server-arm64/Dockerfile : compilation de sphn avec CMake 4.
ENV CMAKE_POLICY_VERSION_MINIMUM=3.5

WORKDIR /app
ENV UV_COMPILE_BYTECODE=1 UV_LOCKED=1 UV_NO_CACHE=1

RUN --mount=type=bind,source=uv.lock,target=uv.lock \
    --mount=type=bind,source=pyproject.toml,target=pyproject.toml \
    uv run --no-dev echo hello

# ---------- Étape 2 : image finale ----------
FROM ghcr.io/astral-sh/uv:0.13.15-trixie-slim
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl ca-certificates libopus0 ffmpeg \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
ENV UV_COMPILE_BYTECODE=1 UV_LOCKED=1
# Python géré par uv et environnement virtuel, aux mêmes chemins qu'à la construction.
COPY --from=construction /root/.local/share/uv /root/.local/share/uv
COPY --from=construction /app/.venv /app/.venv

COPY . .
# Installe le projet lui-même dans l'environnement dès la construction : rien à télécharger au démarrage.
RUN uv sync --no-dev --no-cache

# Smart Turn v3.2 (pipecat-ai, BSD-2-Clause) : confirmation de fin de tour, voir patches/smart-turn.patch.
# onnxruntime est ajouté hors uv.lock (celui de l'amont n'est pas modifié) ; « uv run » ne le retire pas.
# Le modèle (8,7 Mo, CPU) est figé par révision et somme de contrôle. Inactif sans KYUTAI_SMART_TURN_MODEL.
RUN uv pip install --no-cache --python /app/.venv/bin/python onnxruntime==1.32.0 \
    && mkdir -p /opt/smart-turn \
    && curl --fail --silent --show-error --location --retry 3 -o /opt/smart-turn/smart-turn-v3.2-cpu.onnx \
       https://huggingface.co/pipecat-ai/smart-turn-v3/resolve/f766f81d3cfdf7737ac64aad813d91bbfd56bf93/smart-turn-v3.2-cpu.onnx \
    && echo "2bb026316b14a660486a75b1733cd3fbab8c2fd0314dc9af7be49f8cca967e4f  /opt/smart-turn/smart-turn-v3.2-cpu.onnx" | sha256sum -c -
ENV HOSTNAME="0.0.0.0"

HEALTHCHECK --start-period=60s --start-interval=5s --interval=30s \
    CMD curl --fail --silent --output /dev/null http://localhost:80/metrics || exit 1

# uvicorn en direct pour désactiver la compression des websockets (comme l'amont).
CMD ["uv", "run", "--no-dev", "uvicorn", "unmute.main_websocket:app", "--host", "0.0.0.0", "--port", "80", "--ws-per-message-deflate=false"]
