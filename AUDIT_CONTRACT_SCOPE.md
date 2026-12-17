# AUDIT_CONTRACT_SCOPE — alcance de la verificación externa (bug bounty Lean Client + fair launch)

Fecha: 2026-12-17 (CST). Sustituye la ruta de auditoría externa tradicional por **bug bounty formal
en Lean Client** (https://proofs.leanclient.app/bounties) + **Lean Fair Launch** (ver
`LEAN_CLIENT_LAUNCH.md`). Commit congelado del código/binario: tag firmado `audit-2` (ver
`git describe --tags` en el repo https://github.com/Aethel369/solana-yield-farm-lean). Este
documento acompaña a `AUDIT_PACKAGE.md` y define qué propiedades se financian como proofs
independientes, qué queda fuera del bounty y qué limitaciones conocidas se publican aceptadas. No
es un contrato de auditoría externa cerrado.

## 1. Objeto de la auditoría

* Repositorio: `Aethel369/solana-yield-farm-lean` (Lean 4.36.0 + lean-svm + lean-solana-kit),
  rama `main`, tag firmado `audit-2`.
* Binario: `build/yield_farm.so`, 20 672 bytes,
  SHA-256 `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`.
* Despliegue de referencia: devnet `GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi` (ProgramData
  `6pb4KqPeQHjVpRd5JV87D4pXkX13awZ3KYgQDGr5A1NX`, authority `2n6a2sv67QWaCteydvsAfQEHfPriYQepTCTg9XcdH9Tq`).
  Mainnet **no** desplegado.
* Cadena de reproducción: `Dockerfile` + `scripts/reproduce.sh --long`; logs en `logs/`
  (incluye `logs/reproduce-long-audit2.log`, `logs/fuzz-1000000-seed7.log`, `logs/sha256.log`,
  `logs/proofs.log`, `logs/tests.log`).

### 1.1 Verificación del tag, del árbol y de la cadena tag → árbol → binario → log

El objeto de la auditoría es el commit/tag y el binario, no el estado mutable de devnet. Para
verificar que está leyendo exactamente el código congelado:

```bash
git fetch --tags --force origin
git verify-tag audit-2                 # debe decir: Firma correcta, clave 24E8C29A7E978F0EA73CF72DA346CE966D59115D
git rev-parse audit-2^{commit}         # commit congelado
git rev-parse audit-2^{tree}           # árbol congelado (va en el mensaje firmado del tag)
./scripts/reproduce.sh --long          # sobre ese commit: must exit 0, 102 ok, 0 fallos en 1 000 000 de pasos
sha256sum -c SHA256SUMS                # debe decir: build/yield_farm.so: La suma coincide
```

Anclas verificables de `audit-1` (histórico): tag object
`310adb2fc307ab7e025ffc0cb7891f0935d16365`, commit
`cbe137f9457bc197212a2341f4cb54f6227eca2b`, árbol
`95168631ec379b5cb3a2e9d9b0019039b98c6b47`, archivo tar de `git archive audit-1`
`08e702f74bae58dcd528d9b3e9bf2d8764be300cb84f71caf469d0953000c9c2`. Para `audit-2` los hashes
exactos (commit, árbol, tag object, tar y tgz) están en el mensaje firmado del tag publicado en
origin y en `RESULTADOS` de la ronda; `git verify-tag audit-2` prueba que el tag no fue movido y
`./scripts/reproduce.sh --long` sobre `git rev-parse audit-2^{commit}` reproduce el binario
`00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185` y el log archivado.
El tag firmado con la clave GPG `24E8C29A7E978F0EA73CF72DA346CE966D59115D` (subida a GitHub como
`A346CE966D59115D`); si el auditor no confía en la clave, puede comprobar su huella fuera del repo.

### 1.2 Devnet es entorno de pruebas, no objeto de auditoría

El Programa ID de devnet `GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi` tiene upgrade authority
activa `2n6a2sv67QWaCteydvsAfQEHfPriYQepTCTg9XcdH9Tq` y su binario coincide con `build/yield_farm.so`;
es un entorno de desarrollo. **La auditoría cubre el binario `00291c9e…a7185` y el código de
`audit-2`, no el estado ni la authority de devnet.** La inmutabilidad se garantiza por el hash del
binario y por el diseño `--final` de `scripts/finalize.sh` (que ahora exige `AUDIT_CLEARED` para
`--execute`); mainnet no está desplegado.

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
6. **Reproducibilidad:** reconstruir el binario desde el tag `audit-2` (Docker o máquina limpia),
   verificar SHA-256 y `SHA256SUMS`, y re-ejecutar pruebas LiteSVM (102 checks) y fuzz de
   1 000 000 de pasos (`STEPS=1000000 SEED=7`).
7. **Decisión de whitelist Token-2022:** validar la decisión de mantener 18–23 estricta con el
   censo (`logs/token2022-mainnet-census-summary.txt`) y el plan de ampliación futura de
   `THREAT_MODEL.md` §4; confirmar que no contradice el alcance declarado.

## 2.1 Ruta vigente: bug bounty en Lean Client (sustituye a la auditoría externa tradicional)

* **Directorio y bounty:** https://proofs.leanclient.app (Lean Directory) y
  https://proofs.leanclient.app/bounties (Lean Proof Market). El programa se lista como
  `Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk` tras el despliegue; el directorio muestra
  upgrade authority none, `bytecode == build` (hash `00291c9e…a7185`) y las propiedades probadas.
* **Propiedades que se financiarán como proofs independientes** (cada una con teorema ya existente
  en el repo que sirve de referencia):

  | Propiedad | Teorema de referencia | Qué se pide |
  |---|---|---|
  | Solvencia de recompensas | `reach_solvent_rewards` | `rewardVault ≥ Σ owed` en todo estado alcanzable |
  | Solvencia de stake | `reach_solvent_stake` | `stakeVault == Σ amounts` |
  | Inmutabilidad de parámetros | `params_immutable` | `rate/start/stop/budget` no cambian tras `InitializeFarm` |
  | Salida garantizada | `exit_always_succeeds`, `exit_pays_stake` | `EmergencyExit` devuelve exactamente el stake |
  | Refinamiento del filtro Token-2022 | `mintExts_reads_exactly_tlv` | El bucle de memoria refina al parser puro |
  | No desbordamiento 64-bit | `reach_acc_two_words`, `reach_owed_le_rewardVault` | Las operaciones críticas no desbordan `u64` |

* **Alcance real del bounty:** paga por **proofs formales** sobre el programa desplegado o su
  modelo Lean (el primer proof aceptado por el checker se lleva la recompensa, financiada en SOL o
  `$LEAN` en un vault on-chain; monto inicial sugerido 1–5 SOL por propiedad, creciente con el
  TVL). **No cubre** bugs de integración, económicos ni de CPI: esos siguen cubiertos por
  `THREAT_MODEL.md` (18 vectores) y por un canal de reporte tradicional (formulario/correo con PGP)
  y, cuando crezca el TVL, por un bug bounty externo tipo Immunefi.
* **Fair Launch:** pre-publicación del código y las propiedades en el Lean Directory con ≥ 1 día
  de antelación, términos fijos, precio único para todos los participantes, límites por
  participante y settlement de liquidez (Lean AMM v2 / Meteora / Raydium). Detalle en
  `LEAN_CLIENT_LAUNCH.md` Fase 3.

## 3. Gaps conocidos: aceptados y publicados como limitaciones de alcance (no bloqueos de código)

Se aceptan y publican explícitamente como *known gaps*:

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

## 4. Entregables esperados de la verificación externa (bounty + fair launch)

* **Proofs aceptados por el checker de Lean Client** para las propiedades financiadas,
  reemplazables/independientes de los teoremas del repo, con la recompensa liberada al primer
  proof aceptado.
* **Listado en el Lean Directory** con los tres hechos verificables: upgrade authority none,
  `bytecode == build` (`00291c9e…a7185`) y propiedades probadas.
* **Evidencia pública del fair launch:** términos, tokenomics, propiedades financiadas, enlace al
  bounty y fecha fija; sin cambios posteriores al anuncio.
* **Canal de reporte** para bugs de integración/económicos fuera del alcance del bounty Lean
  Client, remitiendo a `THREAT_MODEL.md`.
* **Cambios de código:** si el bounty o un reporte obligan a tocar cualquier línea de `YieldFarm/`
  o el `Dockerfile`/toolchain, se publica un nuevo tag `audit-3` (con su propio
  `reproduce.sh --long`) y un nuevo binario; el alcance de este documento no cubre el binario
  modificado.

## 4.1 Criterio de cierre del waiver (definition of done)

El waiver de verificación externa se considera **operativo** cuando se cumplen estos puntos:
1. el titular registra `AUDIT_CLEARED` (local, no commiteado) declarando la política de bug bounty
   en Lean Client + fair launch, con tag/commit, hash del binario y Program ID de mainnet;
2. `scripts/finalize.sh --execute --cluster mainnet` despliega `00291c9e…a7185` con `--final` y la
   verificación posterior confirma authority nula y hash idéntico en cadena;
3. el programa está listado en el Lean Directory y los bounties de las propiedades de §2.1 están
   financiados, con enlace publicado en `README.md`, `AUDIT_PACKAGE.md` y el fair launch;
4. el fair launch se anuncia con ≥ 1 día de antelación, términos fijos y precio único, y la web se
   abre después con evidencia de proofs, hash y ausencia de admin.
Los *known gaps* de §3 no bloquean esta ruta: son limitaciones públicas declaradas. Un hallazgo
crítico/alto de integración o económico se trata por el canal de reporte y, si exige cambio de
código, por un nuevo tag y nuevo binario (no se puede corregir en mainnet sin authority).

## 5. Fuera de alcance

* Auditoría del compilador `lean-svm`/Lean 4.36.0 y de la cadena de confianza de compilación.
* Auditoría de la blockchain Solana, de SPL Token/Token-2022 como programas, o de los clientes
  TypeScript fuera de la verificación funcional declarada.
* **El bug bounty de Lean Client no cubre** bugs de integración, económicos ni de CPI; esos quedan
  en el canal de reporte tradicional y en `THREAT_MODEL.md`, y en un bug bounty externo cuando el
  TVL lo justifique.
* El despliegue en mainnet se ejecuta con el waiver `AUDIT_CLEARED` de esta ruta (bug bounty +
  fair launch); no hay auditoría externa tradicional ni informe de auditor de terceros.
