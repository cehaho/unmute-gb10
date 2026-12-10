# moshi-server (STT + TTS Kyutai) pour GB10 : ARM64, GPU sm_121, CUDA 13.
# L'amont (unmute-src/services/moshi-server/public.Dockerfile) ne gère que x86_64 / CUDA 12.
# Recette inspirée du portage Jetson Thor (github.com/webscit/unmute, branche ft/jetson-thor) :
#  - moshi-server compilé depuis les sources (kyutai-labs/moshi @ 4fae088, version 0.6.4, celle visée par Unmute)
#    avec candle 0.9.2 au lieu de 0.9.1 : candle 0.9.1 (cudarc 0.16) ne connaît pas CUDA 13 ;
#  - cible GPU sm_121 (CUDA_COMPUTE_CAP), options ARM fp16/fhm nécessaires à candle ;
#  - torch 2.9.1+cu130 et sphn compilé sur place (voir pyproject.toml).
# Contexte de construction : /opt/stacks/unmute (voir compose.yaml). Compilation : 15-30 min la 1re fois.
FROM nvidia/cuda:13.0.2-devel-ubuntu24.04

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

# Environnement Python (python 3.12.8 + moshi + torch cu130 ; sphn compilé depuis les sources)
# dans /app/moshi-server/.venv
COPY moshi-server-arm64/pyproject.toml ./moshi-server/pyproject.toml
RUN uv sync --project ./moshi-server --no-install-project \
    && uv export --project ./moshi-server --no-emit-project --frozen > ./moshi-server/versions-installees.txt

# Sources de moshi-server, passage à candle 0.9.2 (CUDA 13), options ARM.
RUN git clone https://github.com/kyutai-labs/moshi.git /opt/moshi \
    && cd /opt/moshi && git checkout 4fae088e130f6b44d489aefc0ef1836745e921de \
    && cd rust \
    && sed -i -E 's/^(candle[a-z-]* = .*)"0\.9\.1"/\1"0.9.2"/' Cargo.toml \
    && grep -n '^candle' Cargo.toml \
    && mkdir -p .cargo \
    && printf '[build]\nrustflags = ["-Ctarget-feature=+fp16,+fhm"]\n' > .cargo/config.toml

# Compilation avec CUDA, liée au libpython de l'environnement ci-dessus.
# CXXFLAGS : correctif amont pour sentencepiece avec les GCC récents.
ENV CUDA_COMPUTE_CAP=121 \
    RUST_BACKTRACE=1
RUN cd /opt/moshi/rust \
    && export PYO3_PYTHON=/app/moshi-server/.venv/bin/python \
    && export LD_LIBRARY_PATH="$($PYO3_PYTHON -c 'import sysconfig; print(sysconfig.get_config_var("LIBDIR"))'):$LD_LIBRARY_PATH" \
    && export CXXFLAGS="-include cstdint" \
    && cargo build --release --features cuda --bin moshi-server \
    && install -D target/release/moshi-server /root/.cargo/bin/moshi-server \
    && cp Cargo.lock /app/moshi-server/Cargo.lock.utilise \
    && rm -rf target /root/.cargo/registry /root/.cargo/git

# Configurations amont (stt.toml, tts.toml) ; le compose peut en monter d'autres par-dessus.
COPY unmute-src/services/moshi-server/configs ./configs
COPY moshi-server-arm64/start.sh moshi-server-arm64/telecharger_voix.py ./

# Premier démarrage : téléchargement des modèles, d'où le délai de grâce.
HEALTHCHECK --start-period=10m \
    CMD curl --fail http://localhost:8080/api/build_info || exit 1
EXPOSE 8080

ENTRYPOINT ["uv", "run", "--no-sync", "--project", "./moshi-server", "./start.sh"]
