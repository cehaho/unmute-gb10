# moshi-server (STT + TTS Kyutai) pour GB10 : ARM64, GPU sm_121, CUDA 13.
# L'amont (unmute-src/services/moshi-server/public.Dockerfile) ne gère que x86_64 / CUDA 12.
# Recette inspirée du portage Jetson Thor (github.com/webscit/unmute, branche ft/jetson-thor) :
#  - moshi-server compilé depuis les sources (kyutai-labs/moshi @ 4fae088, version 0.6.4, celle visée par Unmute)
#    avec candle 0.9.2 au lieu de 0.9.1 : candle 0.9.1 (cudarc 0.16) ne connaît pas CUDA 13 ;
#  - cible GPU sm_121 (CUDA_COMPUTE_CAP), options ARM fp16/fhm nécessaires à candle ;
#  - torch 2.9.1+cu130 et sphn compilé sur place (voir pyproject.toml).
# Versions verrouillées : uv.lock (Python) et Cargo.lock (Rust), relevés sur l'image testée.
# Deux étapes : « construction » (compilateurs) puis image finale sans eux.
# Contexte de construction : la racine du dépôt (voir compose.yaml).

# ---------- Étape 1 : construction ----------
FROM nvidia/cuda:13.0.2-devel-ubuntu24.04 AS construction

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl build-essential ca-certificates libssl-dev git pkg-config cmake wget libopus-dev \
    && rm -rf /var/lib/apt/lists/*

RUN curl https://sh.rustup.rs -sSf | sh -s -- -y --profile minimal
ENV PATH="/root/.cargo/bin:$PATH"

COPY --from=ghcr.io/astral-sh/uv:0.13.14 /uv /uvx /bin/

# sphn (audio, pas de paquet ARM64) est compilé sur place : il utilise l'Opus du système (libopus-dev) ;
# à défaut il recompile Opus, ce que CMake 4 refuse sans ce réglage.
ENV CMAKE_POLICY_VERSION_MINIMUM=3.5

WORKDIR /app

# Environnement Python (python 3.12.8 + moshi + torch cu130 ; sphn compilé) dans /app/moshi-server/.venv
COPY moshi-server-arm64/pyproject.toml moshi-server-arm64/uv.lock ./moshi-server/
RUN uv sync --locked --project ./moshi-server --no-install-project --no-cache

# Sources de moshi-server, passage à candle 0.9.2 (CUDA 13), options ARM.
RUN git clone https://github.com/kyutai-labs/moshi.git /opt/moshi \
    && cd /opt/moshi && git checkout 4fae088e130f6b44d489aefc0ef1836745e921de \
    && cd rust \
    && sed -i -E 's/^(candle[a-z-]* = .*)"0\.9\.1"/\1"0.9.2"/' Cargo.toml \
    && grep -n '^candle' Cargo.toml \
    && mkdir -p .cargo \
    && printf '[build]\nrustflags = ["-Ctarget-feature=+fp16,+fhm"]\n' > .cargo/config.toml
COPY moshi-server-arm64/Cargo.lock /opt/moshi/rust/Cargo.lock

# Compilation avec CUDA, liée au libpython de l'environnement ci-dessus.
# CXXFLAGS : correctif amont pour sentencepiece avec les GCC récents.
ENV CUDA_COMPUTE_CAP=121
RUN cd /opt/moshi/rust \
    && export PYO3_PYTHON=/app/moshi-server/.venv/bin/python \
    && export LD_LIBRARY_PATH="$($PYO3_PYTHON -c 'import sysconfig; print(sysconfig.get_config_var("LIBDIR"))'):$LD_LIBRARY_PATH" \
    && export CXXFLAGS="-include cstdint" \
    && cargo build --locked --release --features cuda --bin moshi-server

# ---------- Étape 2 : image finale ----------
# Image « runtime » : bibliothèques CUDA 13 (cuBLAS, cuRAND, NVRTC) sans les compilateurs.
FROM nvidia/cuda:13.0.2-runtime-ubuntu24.04
# gcc/g++ restent nécessaires à l'exécution : le TTS optimise son modèle avec torch.compile au démarrage.

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl ca-certificates libssl3t64 libopus0 gcc g++ libc6-dev \
    && rm -rf /var/lib/apt/lists/*

COPY --from=ghcr.io/astral-sh/uv:0.13.14 /uv /uvx /bin/

WORKDIR /app
# Python géré par uv, environnement virtuel et binaire, aux mêmes chemins qu'à la construction.
COPY --from=construction /root/.local/share/uv /root/.local/share/uv
COPY --from=construction /app/moshi-server /app/moshi-server
COPY --from=construction /opt/moshi/rust/target/release/moshi-server /root/.cargo/bin/moshi-server

# Configurations amont (stt.toml, tts.toml) ; le compose peut en monter d'autres par-dessus.
COPY unmute-src/services/moshi-server/configs ./configs
COPY moshi-server-arm64/start.sh moshi-server-arm64/telecharger_voix.py ./

ENV RUST_BACKTRACE=1
# Premier démarrage : téléchargement des modèles (plusieurs Go), d'où le long délai de grâce.
HEALTHCHECK --start-period=60m --start-interval=15s --interval=30s \
    CMD curl --fail --silent --output /dev/null http://localhost:8080/api/build_info || exit 1
EXPOSE 8080

ENTRYPOINT ["uv", "run", "--no-sync", "--project", "./moshi-server", "./start.sh"]
