#!/usr/bin/env bash
# Reconstruye build/yield_farm.so desde cero, comprueba que su SHA-256 coincide con SHA256SUMS,
# reejecuta la verificación formal y las pruebas LiteSVM, y guarda las salidas en logs/.
#
#   scripts/reproduce.sh          # build + hash + proofs + test (3000 pasos estructurados)
#   scripts/reproduce.sh --long   # además: fuzz 100k (semillas 1 y 2) y 1M (semilla 7)
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.elan/bin:$PATH"
mkdir -p logs

echo "== herramientas =="
{
  lean --version
  cargo --version
  rustc --version
  sha256sum --version | sed -n '1p'
} | tee logs/toolchain.log

echo "== sin 'sorry' en la verificación formal =="
if grep -rn --include='*.lean' -w sorry YieldFarm YieldFarm.lean; then
  echo "ERROR: hay sorry en las pruebas formales" >&2
  exit 1
fi

echo "== build limpio (sólo build/: los artefactos de cargo se reutilizan) =="
rm -rf build
make 2>&1 | tee logs/build.log

echo "== hash del binario =="
sha256sum build/yield_farm.so | tee logs/sha256.log
sha256sum -c SHA256SUMS | tee -a logs/sha256.log

echo "== proofs (lake build + #print axioms) =="
make proofs 2>&1 | tee logs/proofs.log

echo "== pruebas LiteSVM (fuzz estructurado, 3000 pasos) =="
RUSTC_WRAPPER= cargo run --release --manifest-path tests/Cargo.toml 2>&1 | tee logs/tests.log

if [ "${1:-}" = "--long" ]; then
  for spec in "100000 1" "100000 2" "1000000 7"; do
    steps="${spec% *}"
    seed="${spec#* }"
    echo "== fuzz estructurado: $steps pasos, semilla $seed =="
    RUSTC_WRAPPER= STEPS="$steps" SEED="$seed" \
      cargo run --release --manifest-path tests/Cargo.toml \
      2>&1 | tee "logs/fuzz-$steps-seed$seed.log"
  done
fi

echo "OK: binario, teoremas y pruebas reproducidos."
