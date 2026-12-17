#!/usr/bin/env bash
# Finaliza el programa en la cadena: lo deja sin upgrade authority (--final).
#
# SEGURIDAD: sin --execute el script hace SOLO comprobaciones y muestra el plan (dry-run).
# Con --execute ejecuta la transacción --final y deja el programa inmutable para siempre.
#
#   scripts/finalize.sh --dry-run
#   scripts/finalize.sh --execute --cluster devnet
#   scripts/finalize.sh --execute --cluster mainnet --program-id <ID> --program-key keys/<key>.json \
#     --payer <ruta-al-keypair-o-pubkey-de-la-wallet-pagadora>
#
# La wallet pagadora (fee payer y authority) se indica con --payer o la variable PAYER_KEYPAIR;
# --payer acepta la ruta de un keypair (se usa también --keypair) o una pubkey: en ese caso el
# keypair sale de PAYER_KEYPAIR/--keypair/~/.config/solana/id.json y se exige que su pubkey coincida.
#
# Pasos: (1) comprueba build/yield_farm.so contra SHA256SUMS; (2) consulta el programa en la
# cadena; (3) si ya está desplegado, exige que el binario desplegado (solana program dump) tenga
# el mismo SHA-256 que el local y que la authority sea el firmante; (4) ejecuta `--final`
# (o `solana program deploy --final` si todavía no existe); (5) registra Program ID, hash y
# ausencia de upgrade authority en logs/finalize.log.
set -euo pipefail
cd "$(dirname "$0")/.."

CLUSTER="devnet"
PROGRAM_ID="${PROGRAM_ID:-GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi}"
PROGRAM_KEY="keys/yield_farm-keypair.json"
KEYPAIR="${KEYPAIR:-${PAYER_KEYPAIR:-$HOME/.config/solana/id.json}}"
EXPECTED_PAYER=""
EXECUTE=0

while [ $# -gt 0 ]; do
  case "$1" in
    --execute) EXECUTE=1; shift ;;
    --dry-run) EXECUTE=0; shift ;;
    --cluster) CLUSTER="$2"; shift 2 ;;
    --program-id) PROGRAM_ID="$2"; shift 2 ;;
    --program-key) PROGRAM_KEY="$2"; shift 2 ;;
    --keypair) KEYPAIR="$2"; shift 2 ;;
    --payer)
      if [ -f "$2" ]; then
        KEYPAIR="$2"
      else
        EXPECTED_PAYER="$2"
      fi
      shift 2 ;;
    -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
    *) echo "argumento desconocido: $1" >&2; exit 2 ;;
  esac
done

# Regla técnica de congelación: --execute requiere el visto bueno de auditoría (AUDIT_CLEARED).
# El archivo NO existe en el repo congelado; sólo se crea tras el go del auditor.
if [ "$EXECUTE" = 1 ] && [ ! -f AUDIT_CLEARED ]; then
  echo "ERROR: waiver de verificación externa no registrado: falta el archivo AUDIT_CLEARED en la raíz del repo." >&2
  echo "       Ver LEAN_CLIENT_LAUNCH.md y AUDIT_CONTRACT_SCOPE.md (ruta de lanzamiento: bug bounty + fair launch)." >&2
  echo "       Sólo se permite --dry-run hasta entonces." >&2
  exit 1
fi

mkdir -p logs
LOG="logs/finalize.log"
[ "$EXECUTE" = 1 ] || LOG="logs/finalize-dryrun.log"
exec > >(tee "$LOG") 2>&1

echo "== finalize $(date -u +%Y-%m-%dT%H:%M:%SZ) cluster=$CLUSTER program=$PROGRAM_ID execute=$EXECUTE =="

for bin in solana sha256sum python3; do
  command -v "$bin" >/dev/null || { echo "ERROR: falta $bin"; exit 1; }
done

echo "== 1. hash local =="
sha256sum -c SHA256SUMS
LOCAL_HASH="$(awk '{print $1}' SHA256SUMS)"
echo "local: $LOCAL_HASH"

echo "== 2. estado del programa en $CLUSTER =="
set +e
SHOW_JSON="$(solana program show --output json "$PROGRAM_ID" --url "$CLUSTER" 2>&1)"
SHOW_STATUS=$?
set -e
if [ "$SHOW_STATUS" -ne 0 ]; then
  echo "el programa $PROGRAM_ID no existe en $CLUSTER (o falló la consulta):"
  echo "$SHOW_JSON" | head -5
  ACTION="deploy"
else
  echo "$SHOW_JSON"
  AUTHORITY="$(printf '%s' "$SHOW_JSON" | python3 -c 'import sys,json; a=json.load(sys.stdin).get("authority"); print("" if a in (None,"","none","null") else a)')"
  echo "authority: ${AUTHORITY:-(ninguna)}"
  if [ -z "$AUTHORITY" ]; then
    echo "OK: el programa ya no tiene upgrade authority (inmutable). No hay nada que hacer."
    exit 0
  fi
  ACTION="finalize"

  echo "== 3. el binario desplegado coincide con el local =="
  TMP_SO="$(mktemp -t deployed-yield-farm.XXXXXX.so)"
  trap 'rm -f "$TMP_SO"' EXIT
  solana program dump "$PROGRAM_ID" "$TMP_SO" --url "$CLUSTER"
  DEPLOYED_HASH="$(sha256sum "$TMP_SO" | awk '{print $1}')"
  echo "desplegado: $DEPLOYED_HASH"
  if [ "$DEPLOYED_HASH" != "$LOCAL_HASH" ]; then
    echo "ERROR: el binario desplegado NO coincide con build/yield_farm.so; no se finaliza." >&2
    exit 1
  fi
  echo "OK: hash desplegado == hash local"

  echo "== 4. el firmante es la upgrade authority =="
  SIGNER="$(solana-keygen pubkey "$KEYPAIR")"
  echo "firmante: $SIGNER"
  if [ -n "$EXPECTED_PAYER" ] && [ "$SIGNER" != "$EXPECTED_PAYER" ]; then
    echo "ERROR: $KEYPAIR ($SIGNER) no es la wallet pagadora esperada ($EXPECTED_PAYER)." >&2
    exit 1
  fi
  if [ "$SIGNER" != "$AUTHORITY" ]; then
    echo "ERROR: $KEYPAIR ($SIGNER) no es la upgrade authority ($AUTHORITY)." >&2
    exit 1
  fi
  echo "OK: firmante == authority"
fi

# Comprobación de la wallet pagadora antes de ejecutar (también en deploy inicial).
if [ -n "$EXPECTED_PAYER" ]; then
  SIGNER_ALL="$(solana-keygen pubkey "$KEYPAIR")"
  echo "wallet pagadora: $SIGNER_ALL (esperada: $EXPECTED_PAYER)"
  if [ "$SIGNER_ALL" != "$EXPECTED_PAYER" ]; then
    echo "ERROR: $KEYPAIR ($SIGNER_ALL) no es la wallet pagadora esperada ($EXPECTED_PAYER)." >&2
    exit 1
  fi
  echo "OK: keypair local == wallet pagadora"
fi

if [ "$EXECUTE" != 1 ]; then
  echo "== DRY-RUN: no se ejecuta nada. Para finalizar de verdad usa --execute =="
  if [ "$ACTION" = "finalize" ]; then
    echo "solana program set-upgrade-authority $PROGRAM_ID --final --keypair $KEYPAIR --url $CLUSTER"
  else
    echo "solana program deploy build/yield_farm.so --program-id $PROGRAM_KEY --fee-payer $KEYPAIR --final --url $CLUSTER"
  fi
  exit 0
fi

echo "== 5. ejecutando $ACTION =="
if [ "$ACTION" = "finalize" ]; then
  solana program set-upgrade-authority "$PROGRAM_ID" --final --keypair "$KEYPAIR" --url "$CLUSTER"
else
  [ -f "$PROGRAM_KEY" ] || { echo "ERROR: no existe $PROGRAM_KEY (necesario para desplegar por primera vez)"; exit 1; }
  solana program deploy build/yield_farm.so --program-id "$PROGRAM_KEY" --fee-payer "$KEYPAIR" --final --url "$CLUSTER"
fi

echo "== 6. verificación posterior =="
SHOW_AFTER="$(solana program show --output json "$PROGRAM_ID" --url "$CLUSTER")"
echo "$SHOW_AFTER"
AUTH_AFTER="$(printf '%s' "$SHOW_AFTER" | python3 -c 'import sys,json; a=json.load(sys.stdin).get("authority"); print("" if a in (None,"","none","null") else a)')"
if [ -n "$AUTH_AFTER" ]; then
  echo "ERROR: el programa sigue teniendo authority ($AUTH_AFTER)" >&2
  exit 1
fi
TMP_AFTER="$(mktemp -t deployed-after.XXXXXX.so)"
solana program dump "$PROGRAM_ID" "$TMP_AFTER" --url "$CLUSTER"
AFTER_HASH="$(sha256sum "$TMP_AFTER" | awk '{print $1}')"
rm -f "$TMP_AFTER"
echo "program id: $PROGRAM_ID"
echo "hash en cadena: $AFTER_HASH"
echo "upgrade authority: (ninguna)"
if [ "$AFTER_HASH" != "$LOCAL_HASH" ]; then
  echo "ERROR: el hash tras finalizar no coincide con el local" >&2
  exit 1
fi
echo "OK: programa inmutable, binario verificado y sin upgrade authority."
