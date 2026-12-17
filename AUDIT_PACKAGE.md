# AUDIT_PACKAGE — paquete de evidencia para la verificación externa (bug bounty Lean Client + fair launch)

Fecha: 2026-12-17 (CST). Repo: https://github.com/Aethel369/solana-yield-farm-lean (rama `main`).
Ruta vigente: **bug bounty formal en Lean Client** (https://proofs.leanclient.app/bounties) +
**Lean Fair Launch** (https://proofs.leanclient.app, Lean Directory). Sustituye a la auditoría
externa tradicional; detalle de fases en `LEAN_CLIENT_LAUNCH.md`. Este documento resume qué
propiedades se financian como proofs independientes, con qué comandos se re-verifica el binario y
qué no se demuestra. Para el alcance y los gaps públicos, `AUDIT_CONTRACT_SCOPE.md`; para el
despliegue, `MAINNET_CHECKLIST.md` y `LEAN_CLIENT_LAUNCH.md`.

## (a) Binario y artefactos

| Artefacto | Valor |
|---|---|
| `build/yield_farm.so` | 20 672 bytes |
| SHA-256 | `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185` |
| Program ID (devnet) | `GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi` |
| ProgramData (devnet) | `6pb4KqPeQHjVpRd5JV87D4pXkX13awZ3KYgQDGr5A1NX` |
| Upgrade authority | `2n6a2sv67QWaCteydvsAfQEHfPriYQepTCTg9XcdH9Tq` |
| Toolchain | Lean 4.36.0 (`leanprover/lean4:v4.36.0`), rustc/cargo 1.100.1, Docker `debian:bookworm-slim` |
| Reproducción | `Dockerfile` multi-stage + `scripts/reproduce.sh`; build con caché en 42,8 s (`logs/docker-buildx-102-cache2.log`) |
| `SHA256SUMS` | `00291c9e…a7185  build/yield_farm.so` (verificado con `sha256sum -c`) |

El binario no cambió en las rondas de formalización (sólo se añadieron módulos Lean de prueba y
documentación; `Program.lean` es el mismo y `reproduce.sh` reconstruye el mismo hash).

## (b) Comandos de re-verificación

```bash
cd /home/aethel117/lean-yield-farm
./scripts/reproduce.sh                 # build limpio + SHA256SUMS + proofs + 102 checks LiteSVM
./scripts/reproduce.sh --long          # + fuzz 100k (semillas 1,2) y 1M (semilla 7)
make proofs && lake env lean scripts/axioms.lean   # teoremas y axiomas
docker buildx build --load --progress=plain -t yield-farm-repro .
docker run --rm yield-farm-repro sha256sum build/yield_farm.so
cd clients/ts && npm install && npm run build
node dist/index.js verify <FARM_PUBKEY>            # invariantes on-chain (5 comprobaciones)
./scripts/finalize.sh --dry-run                    # hash desplegado == local; firmante == authority
```

Resultados esperados (salidas reales en `logs/`):
- `sha256sum -c SHA256SUMS` → `build/yield_farm.so: La suma coincide`.
- `logs/tests.log` → `102 ok, 0 fallos`.
- `logs/proofs.log` → todos los teoremas sin `sorryAx`; sólo `propext`, `Quot.sound`,
  `Classical.choice` según el caso.
- `logs/docker-buildx-102-cache2.log` → `#15 DONE 42.8s`, `102 ok, 0 fallos`, mismo hash.
- `verify` → `OK: invariantes verificadas on-chain` (5 líneas `ok`).
- `finalize.sh --dry-run` → `OK: hash desplegado == hash local` y `OK: firmante == authority`;
  `--execute` se ejecuta con el waiver `AUDIT_CLEARED` de la ruta Lean Client (bug bounty + fair
  launch), no de una auditoría externa.

## (c) Teoremas y axiomas (salida de `lake env lean scripts/axioms.lean`)

Contabilidad y aritmética (`Theorems.lean`, `Overflow.lean`): `reach_inv`,
`reach_rewards_bounded`, `reach_solvent_rewards`, `reach_solvent_stake`, `withdraw_succeeds`,
`withdraw_settles`, `claim_twice_second_zero`, `exit_always_succeeds`, `exit_pays_stake`,
`params_immutable`, `fixed_point_step`, `earned_split`, y los de `Overflow.lean`
(`reach_accW_le`, `reach_accW_lt`, `reach_accF_lt`, `reach_acc_two_words`, `mark_le_acc`,
`reach_owed_le_budget`, `reach_total_le_stakeVault`, etc.).

Token-2022 (`TokenPolicy.lean`, `TokenPolicyRefines.lean`, salida real):

```
'YieldFarm.TokenPolicy.mintExtsOK_rejects_dangerous' does not depend on any axioms
'YieldFarm.TokenPolicy.mintExtsOK_accepts_safe' depends on axioms: [propext]
'YieldFarm.TokenPolicy.mintExtsOK_short' depends on axioms: [propext, Quot.sound]
'YieldFarm.TokenPolicy.mintExtsOK_overshoot' depends on axioms: [propext, Quot.sound]
'YieldFarm.TokenPolicy.mintExtsOK_fuel_bound' depends on axioms: [propext, Quot.sound]
'YieldFarm.TokenPolicy.mintExts_fuel_bound' depends on axioms: [propext, Quot.sound]
'YieldFarm.TokenPolicyRefines.readU16_toNat_tlvType' depends on axioms: [propext, Quot.sound]
'YieldFarm.TokenPolicyRefines.readU16_eq_tlvType_mem' depends on axioms: [propext, Quot.sound]
'YieldFarm.TokenPolicyRefines.readU16_eq_tlvType_mem_add' depends on axioms: [propext, Quot.sound]
'YieldFarm.TokenPolicyRefines.mintExts_reads_exactly_tlv' depends on axioms: [propext, Classical.choice, Quot.sound]
'YieldFarm.TokenPolicyRefines.mintExts_166_reads_exactly_tlv' depends on axioms: [propext, Classical.choice, Quot.sound]
```

`accrue` (`AccrueRefines.lean`): `accrue_early_le_last`, `accrue_empty_total` (ramas tempranas;
`[propext, Classical.choice, Quot.sound]`).

## (d) Gaps formales conocidos

1. **Refinamiento bytecode ↔ modelo/fuente:** `Refines Built.yield_farm YieldFarm.entrypoint` no
   está demostrado; `lsk prove` no cubre este tamaño. Mitigación: 102 checks LiteSVM + fuzz
   diferencial de 1 000 000 de pasos (`logs/fuzz-1000000-seed7.log`).
2. **Rama general de `accrue`:** no refinada (`lsk prove` no cubre `checkedMul64`/`mulDiv64`/
   bucles); dos ramas triviales demostradas. Mitigación: fuzz 1M + prueba diferencial contra
   `Model.accrue` + `fixed_point_step`.
3. **Semántica completa de SPL Token/Token-2022:** sólo se filtra el TLV del mint y se prueban
   transferencias reales por CPI en LiteSVM; no hay modelo formal de SPL Token/Token-2022 ni de
   autoridades/extensiones de cuenta.
4. **Modelo económico formal:** los 18 vectores del `THREAT_MODEL.md` están analizados
   cualitativamente (slots, congestión, front-running, redondeo, incentivos de `Harvest`, etc.), sin
   modelo económico formal; los teoremas contables acotan redondeo, solvencia y tope de recompensa.

**Cerrado en esta ronda:** la correspondencia `SolanaM` ↔ `TokenPolicy`
(`mintExts_reads_exactly_tlv` y `mintExts_166_reads_exactly_tlv`), incluyendo el orden de
chequeos del combustible (`mintExts_fuel_bound`).

## (e) Vectores del THREAT_MODEL

`THREAT_MODEL.md` cubre 18 vectores: 1 reloj/slots, 2 congestión/spam, 3 front-running/sandwich,
4 Token-2022 extensiones peligrosas, 5 mints con autoridades, 6 extensiones que alteran importes,
7 reentrancy/callback, 8 spam de cuentas, 9 cuentas de token especiales en vaults, 10 confusión de
cuentas, 11 redondeo, 12 límite de recompensas, 13 salida garantizada, 14 administración, 15 capital
no reclamado, 16 depósitos tardíos/flash loans, 17 upgrade authority, 18 refinamiento y confianza
en el compilador. Cada uno tiene estado (mitigado/no aplicable/etc.) y evidencia.

## (f) Decisión de whitelist Token-2022 y justificación

**Decisión (2026-12-16): mantener opción (a), whitelist estricta 18–23** (SPL Token clásico o
Token-2022 con extensiones sólo de metadatos/grupos). Evidencia:
- Censo (`scripts/token2022_census.cjs`, `logs/token2022-mainnet-census.json` y
  `logs/token2022-mainnet-census-summary.txt`): 3 852 tokens verificados de Jupiter → 2 532 mints
  Token-2022; aceptados 271 (10,7 %: 4 sin extensiones + 267 sólo 18–23); rechazados 2 261 (89,3 %).
- Censo de configuraciones: de los 2 261 rechazados, sólo **4** (0,18 %) tienen todas sus
  extensiones peligrosas inertes hoy y **1** es inmutable; **2 257** (99,82 %) tienen alguna activa
  (2 171 ConfidentialTransferMint con authority no nula; 1 691 PermanentDelegate con delegate no
  nulo; 2 177 hooks inertes con authority no nula que puede apuntarlos a un programa).
- Ampliar a configuración inerte (opción b) sólo añadiría 4 mints (275 = 10,9 %); casi todas las
  configuraciones inertes son mutables después. La opción (c) (aceptar todo) se descarta por riesgo
  de transfer hook / permanent delegate / paused. Plan de ampliación futura en `THREAT_MODEL.md` §4.
- Límites del censo: muestra de la lista verificada de Jupiter, no de toda la cadena
  (`getProgramAccounts` sobre Token-2022 está rechazado por los RPC públicos).

## (g) Qué se pide en la ruta vigente y fuera de alcance

* **Listado en Lean Directory** (`proofs.leanclient.app`): al listar `Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk`
  debe mostrarse upgrade authority none, `bytecode == build` (hash `00291c9e…a7185`) y las
  propiedades probadas de este paquete.
* **Bounty Lean Client** (`proofs.leanclient.app/bounties`): financiar proofs independientes de
  `reach_solvent_rewards`, `reach_solvent_stake`, `params_immutable`, `exit_always_succeeds` /
  `exit_pays_stake`, `mintExts_reads_exactly_tlv` y de no-desbordamiento `u64`
  (`reach_acc_two_words`, `reach_owed_le_rewardVault`); 1–5 SOL por propiedad como señal inicial,
  creciente con el TVL, pagado al primer proof aceptado por el checker.
* **Qué paga el bounty y qué no:** paga por **proofs formales** sobre el programa o su modelo
  Lean. **No** cubre bugs de integración, económicos ni de CPI; esos siguen el canal de reporte de
  `THREAT_MODEL.md` (18 vectores) y, cuando crezca el TVL, un bug bounty tradicional (Immunefi o
  similar).
* **Fair Launch:** pre-publicación de código y propiedades con ≥ 1 día de antelación, términos
  fijos, precio único, límites por participante y settlement de liquidez (Lean AMM v2 / Meteora /
  Raydium); ver `LEAN_CLIENT_LAUNCH.md` Fase 3.
* **Alcance de la re-verificación** (para quien tome un bounty): revisión de `Program.lean` frente
  a `Model.lean`/`Theorems.lean`; CPI a SPL Token/Token-2022 y filtro de extensiones; vectores
  económicos; reproducción y rerun del fuzz 1M; confirmación de hash del binario.
* **Fuera de alcance:** auditoría del compilador `lean-svm`/Lean 4.36.0 (cadena de confianza),
  riesgos de la blockchain Solana y ejecución de `scripts/finalize.sh --execute` por un tercero
  (el keypair del programa no está en el repo).
* **Bounties publicados el 2026-12-17 (0.20 SOL brutos cada uno; 0.19 SOL netos al ganador; vencen
  2027-01-16; vaults canónicos con preflight `ok`, sujeto `model`, flags `["NO_SANITY"]`):**
  [solvencia de recompensas](https://leanclient.app/bounties/7QgEKEsba5VN1GL3qPWdMFFaSJDm13GG45t8fDzSmhCF),
  [solvencia de stake](https://leanclient.app/bounties/dnYd4XGUKc41iEzFHoykBndcWpqBJS8MBFZp9wpitDy),
  [salida garantizada](https://leanclient.app/bounties/BgzLfjrfXbDTMywpScNDXatLGgzTJ7SukL4cArUP2LRd).
  Paquetes y hashes en `bounties/README.md` y `logs/bounty-statements.log`.
* **Estado del despliegue:** devnet con el binario `00291c9e…a7185`; **mainnet desplegado el
  2026-12-17** con Program ID `Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk`, authority none, hash
  on-chain `00291c9e…a7185` verificado (`RESULTADOS - MAINNET.md`), y listado en Lean Proofs:
  https://proofs.leanclient.app/p/Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk (Frozen, code
  matches the Directory; sin bounties ni proof receipts al 2026-12-17). Bounties en
  https://proofs.leanclient.app/bounties — pendientes de financiar (requiere wallet ≥0.1 SOL
  firmando en `leanclient.app/bounties/post`; la wallet `2n6a2…cdH9Tq` quedó en ~0.040 SOL y
  `D1fmKWx…Ga7` con 0.8797 SOL no tiene keypair local). El waiver `AUDIT_CLEARED` (local) refleja
  la ruta de bug bounty + fair launch, no una auditoría externa. Smoke test del cliente TS en
  mainnet (`demo`, `show`, `verify` en verde) en `logs/verify-mainnet-smoke.log`.
