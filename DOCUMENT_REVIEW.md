# DOCUMENT_REVIEW — revisión interna del paquete documental (pre-auditoría)

Fecha: 2026-12-16 (CST). Revisión de consistencia hecha antes de contratar la auditoría del
binario. No sustituye a una auditoría externa.

## Comprobaciones realizadas

| Comprobación | Resultado |
|---|---|
| Hash del binario en `README.md`, `AUDIT.md`, `AUDIT_PACKAGE.md`, `SHA256SUMS` | `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185` en los 4 (20 672 bytes); las únicas menciones a `20 656` son históricas (build anterior de `logs/docker-buildx.log`) |
| `SHA256SUMS` verificado con `sha256sum -c` | `build/yield_farm.so: La suma coincide` (`logs/sha256.log`) |
| Afirmaciones obsoletas de gaps (`TokenPolicy` sin refinar / `mintExts_reads_exactly_tlv` pendiente) | 0 coincidencias en `README.md`, `AUDIT.md`, `THREAT_MODEL.md`, `AUDIT_PACKAGE.md` |
| Teoremas listados en `AUDIT.md` §10 / §13 y `AUDIT_PACKAGE.md` frente a `scripts/axioms.lean` | Los 25 `#print axioms` de `scripts/axioms.lean` están cubiertos (contabilidad, `Overflow`, `TokenPolicy`, `TokenPolicyRefines`, `Refines`) |
| Ausencia de `sorry` | `grep -rn --include='*.lean' -w sorry YieldFarm YieldFarm.lean` sin resultados; `scripts/reproduce.sh` lo comprueba con `set -e` |
| Números del censo | 3 852 verificados, 2 532 Token-2022, 4 sin extensiones, 267 sólo 18–23, 271 aceptados (10,7 %), 2 261 rechazados (89,3 %), 4 inertes hoy / 1 inmutable / 2 257 activos; coherentes entre `THREAT_MODEL.md`, `AUDIT.md`, `AUDIT_PACKAGE.md`, `RESULTADOS.md` y `logs/token2022-mainnet-census-summary.txt` |
| Comandos de re-verificación de `AUDIT.md` §10 y `AUDIT_PACKAGE.md` | Existen `scripts/reproduce.sh`, `scripts/finalize.sh`, `scripts/token2022_census.cjs`, `Dockerfile`, `clients/ts`, `tests/`, `scripts/axioms.lean`; la salida esperada coincide con los logs versionados |
| `--execute` / `--final` no ejecutados | `logs/finalize-dryrun.log` es el único log de finalización; mainnet sin desplegar |

## Hallazgos

* Sin inconsistencias bloqueantes.
* Nota de estilo: `AUDIT_PACKAGE.md` y `AUDIT.md` resumen algunos nombres de teoremas sin el prefijo
  `YieldFarm.`/`YieldFarm.Proofs.`; la lista exacta con espacios de nombres está en
  `scripts/axioms.lean` y `logs/proofs.log`.
* Nota histórica: `logs/docker-buildx.log` (20 656 bytes) y `logs/docker-buildx-102*.log`
  (20 672 bytes) se refieren a builds distintos; `README.md`/`AUDIT.md` lo aclaran.

## Pendiente fuera de esta revisión

* Auditoría externa del binario y del modelo (condición para `scripts/finalize.sh --execute`).
* Rama general de `accrue` y refinamiento bytecode (`lsk prove`), documentados como gaps en
  `AUDIT.md` §12 y `AUDIT_PACKAGE.md` (d).
