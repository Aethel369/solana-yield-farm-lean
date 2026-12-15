# syntax=docker/dockerfile:1
# Entorno fijado para reproducir build/yield_farm.so y verificar la reproducción desde cero.
#
#   docker buildx build --load --progress=plain -t yield-farm-repro .
#   docker run --rm yield-farm-repro sha256sum build/yield_farm.so
#   docker run --rm yield-farm-repro cat logs/sha256.log
#
# Multi-stage: la primera etapa fija la toolchain y ejecuta scripts/reproduce.sh; la etapa final
# (imagen pequeña, sólo el artefacto y sus logs) expone build/yield_farm.so, logs/ y SHA256SUMS.
#
# Versiones fijadas (ver logs/toolchain.log del repo):
#   Lean 4.36.0 (lean-toolchain)          -> elan
#   rustc/cargo 1.100.1                   -> rustup
#   lean-solana-kit v0.2.0 / lean-svm     -> lake-manifest.json (revs fijados)
#   dependencias Rust de tests/           -> tests/Cargo.lock
FROM debian:bookworm-slim AS build

ENV DEBIAN_FRONTEND=noninteractive \
    ELAN_HOME=/opt/elan \
    RUSTUP_HOME=/opt/rustup \
    CARGO_HOME=/opt/cargo \
    PATH=/opt/elan/bin:/opt/cargo/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl git make build-essential clang lld pkg-config libssl-dev \
    && rm -rf /var/lib/apt/lists/*

# Lean 4.36.0 exacto: elan lee lean-toolchain del repo al primer `lake`.
RUN curl -sSfL https://raw.githubusercontent.com/leanprover/elan/master/elan-init.sh \
      | sh -s -- -y --default-toolchain none

# Rust 1.100.1 exacto (rustc/cargo usados en logs/toolchain.log).
RUN curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
      | sh -s -- -y --default-toolchain 1.100.1 --profile minimal --no-modify-path

WORKDIR /work
COPY . .

# Build limpio + hash + proofs + pruebas LiteSVM; las salidas quedan en /work/logs.
RUN ./scripts/reproduce.sh

FROM debian:bookworm-slim AS artifact

RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates coreutils \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /work
COPY --from=build /work/build/yield_farm.so build/yield_farm.so
COPY --from=build /work/logs logs
COPY --from=build /work/SHA256SUMS SHA256SUMS
COPY --from=build /work/README.md /work/AUDIT.md /work/THREAT_MODEL.md ./
COPY --from=build /work/clients/ts/README.md clients/ts/README.md
COPY --from=build /work/scripts scripts

RUN sha256sum -c SHA256SUMS
