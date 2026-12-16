# AUDIT_CONTRACT_SCOPE — alcance propuesto de auditoría (borrador para enviar al auditor)

Fecha: 2026-12-16. Commit congelado para auditoría: tag `audit-1` (ver `git describe --tags`
en el repo https://github.com/Aethel369/solana-yield-farm-lean). Este documento acompaña a
`AUDIT_PACKAGE.md` como base de la propuesta de trabajo con OtterSec o un auditor equivalente.
No sustituye al contrato firmado.

## 1. Objeto de la auditoría

* Repositorio: `Aethel369/solana-yield-farm-lean` (Lean 4.36.0 + lean-svm + lean-solana-kit),
  rama `main`, tag `audit-1`.
* Binario: `build/yield_farm.so`, 20 672 bytes,
  SHA-256 `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`.
* Despliegue de referencia: devnet `GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi` (ProgramData
  `6pb4KqPeQHjVpRd5JV87D4pXkX13awZ3KYgQDGr5A1NX`, authority `2n6a2sv67QWaCteydvsAfQEHfPriYQepTCTg9XcdH9Tq`).
  Mainnet **no** desplegado.
* Cadena de reproducción: `Dockerfile` + `scripts/reproduce.sh --long`; logs en `logs/`
  (incluye `logs/reproduce-long-audit1.log`, `logs/fuzz-1000000-seed7.log`, `logs/sha256.log`,
  `logs/proofs.log`, `logs/tests.log`).

## 2. Alcance pedido

1. **Modelo y programa:** revisión independiente de `Program.lean` frente a `Model.lean`,
   `Theorems.lean` y `Overflow.lean`; identificar discrepancias entre el modelo y el programa
   (instrucciones, cuentas, validaciones, contabilidad de recompensas y desbordamientos).
2. **Teoremas y axiomas:** re-ejecutar `lake env lean scripts/axioms.lean` y `make proofs`;
   confirmar que los 25 teoremas listados no contienen `sorryAx` y sólo usan `propext`,
   `Quot.sound`, `Classical.choice` según el caso. Lista completa en `AUDIT_PACKAGE.md` (c).
3. **Refinamiento parcial y conocido:** revisar `TokenPolicyRefines.lean`
   (`readU16_toNat_tlvType`, `bytesAt_*`, `mintExts_reads_exactly_tlv`,
   `mintExts_166_reads_exactly_tlv`) y `TokenPolicy.lean` (`mintExtsOK_rejects_dangerous`,
   `mintExtsOK_accepts_safe`, `mintExtsOK_short`, `mintExtsOK_overshoot`,
   `mintExtsOK_fuel_bound`). Las cotas `len + 70000 < 2^64` y `off + 4 < 2^64` deben quedar
   explícitamente asumidas; son holgadas para cuentas Solana reales.
4. **Traducción y CPI:** revisar `TokenPolicy` y `Program` frente a la semántica de SPL Token y
   Token-2022 (whitelist 18–23, off-by-one de la cabecera 166, avance `off + 4 + l`, orden de
   chequeos del combustible y truncamiento) y la CPI usada en las instrucciones.
5. **Vectores económicos y operativos:** los 18 vectores de `THREAT_MODEL.md` (slots, congestión,
   front-running/sandwich, redondeo, límite de recompensas, salida garantizada, capital no
   reclamado, depósitos tardíos/flash loans, upgrade authority, etc.).
6. **Reproducibilidad:** reconstruir el binario desde el tag `audit-1` (Docker o máquina limpia),
   verificar SHA-256 y `SHA256SUMS`, y re-ejecutar pruebas LiteSVM (102 checks) y fuzz de
   1 000 000 de pasos (`STEPS=1000000 SEED=7`).
7. **Decisión de whitelist Token-2022:** validar la decisión de mantener 18–23 estricta con el
   censo (`logs/token2022-mainnet-census-summary.txt`) y el plan de ampliación futura de
   `THREAT_MODEL.md` §4; confirmar que no contradice el alcance declarado.

## 3. Gaps conocidos: aceptados como limitaciones de alcance (no bloqueos de código)

Se pide al auditor aceptar explícitamente como *known gaps*:

* **Refinamiento bytecode ↔ modelo/fuente:** `Refines Built.yield_farm YieldFarm.entrypoint` no
  está demostrado; `lsk prove` no cubre el tamaño del programa. Cubierto empíricamente por 102
  checks LiteSVM y fuzz diferencial de 1 000 000 de pasos.
* **Rama general de `accrue`:** no refinada formalmente (`checkedMul64`/`mulDiv64`/acarreo de dos
  palabras y bucles fuera de `lsk prove`); dos ramas tempranas sí están demostradas en
  `AccrueRefines.lean`. Cubierta por fuzz de 1M + prueba diferencial contra `Model.accrue`.
* **Semántica completa de SPL Token/Token-2022:** sólo se filtra el TLV del mint y se prueban
  transferencias reales por CPI en LiteSVM; no hay modelo formal de SPL Token/Token-2022 ni de
  extensiones de cuenta.
* **Modelo económico formal:** los 18 vectores están analizados cualitativamente y acotados por
  los teoremas contables; no hay modelo económico formal.

## 4. Entregables esperados del auditor

* Informe escrito con hallazgos clasificados (crítico / alto / medio / bajo / informativo),
  referencias al código/línea y evidencia reproducible.
* Confirmación de los teoremas y axiomas re-ejecutados y del hash del binario reproducido.
* Declaración explícita de aceptación/rechazo de los known gaps de la sección 3.
* Lista de cambios solicitados (si los hay) y una recomendación go/no-go sobre el despliegue
  inmutable en mainnet.
* Re-auditoría del binario corregido si se cambia cualquier línea de `YieldFarm/` o el
  `Dockerfile`/toolchain; cualquier cambio posterior al tag `audit-1` invalida este alcance
  (requiere nuevo tag `audit-2` y nuevo paquete).

## 5. Fuera de alcance

* Auditoría del compilador `lean-svm`/Lean 4.36.0 y de la cadena de confianza de compilación.
* Auditoría de la blockchain Solana, de SPL Token/Token-2022 como programas, o de los clientes
  TypeScript fuera de la verificación funcional declarada.
* Ejecución de `scripts/finalize.sh --execute` o despliegue en mainnet-beta: **condicionado al
  visto bueno del auditor**; hasta entonces sólo se usa `--dry-run` y no se toca el keypair de
  mainnet.
