# Backend d'Unmute pour ARM64. Contexte de construction : unmute-src/ (voir compose.yaml).
# Écarts avec unmute-src/Dockerfile (étape « prod ») :
#  - Rust et cmake pour compiler sphn (pas de paquet ARM64 sur PyPI) ;
#  - libopus0 et ffmpeg, comme dans le portage Jetson Thor ;
#  - uv récent : le 0.6.17 de l'amont ne comprend pas « exclude-newer = "7 days" » de leur pyproject.toml
#    et refuse le fichier uv.lock.
FROM ghcr.io/astral-sh/uv:0.13.14-debian
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential cmake pkg-config libssl-dev curl ca-certificates libopus0 libopus-dev ffmpeg \
    && rm -rf /var/lib/apt/lists/*
RUN curl https://sh.rustup.rs -sSf | sh -s -- -y --profile minimal
ENV PATH="/root/.cargo/bin:$PATH"
# Voir moshi-server-arm64/Dockerfile : compilation de sphn avec CMake 4.
ENV CMAKE_POLICY_VERSION_MINIMUM=3.5

WORKDIR /app
ENV UV_COMPILE_BYTECODE=1 UV_LOCKED=1

RUN --mount=type=bind,source=uv.lock,target=uv.lock \
    --mount=type=bind,source=pyproject.toml,target=pyproject.toml \
    uv run --no-dev echo hello

COPY . .
ENV HOSTNAME="0.0.0.0"

HEALTHCHECK --start-period=15s \
    CMD curl --fail http://localhost:80/metrics || exit 1

# uvicorn en direct pour désactiver la compression des websockets (comme l'amont).
CMD ["uv", "run", "--no-dev", "uvicorn", "unmute.main_websocket:app", "--host", "0.0.0.0", "--port", "80", "--ws-per-message-deflate=false"]
