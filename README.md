# YieldFarm: una plataforma de yield farming en Solana escrita en Lean 4 y probada formalmente

Una granja de staking con **recompensas proporcionales al stake**: cualquiera la financia, cualquiera deja
tokens en stake y cobra lo que le toca; nadie la administra. El programa on-chain está escrito en Lean 4,
se compila a sBPF v3 con [lean-svm](https://github.com/aeyakovenko/lean-svm) a través de
[lean-solana-kit](https://github.com/Lean-Client/lean-solana-kit), y sus propiedades se demuestran
**en Lean mismo** (`YieldFarm/Theorems.lean`) y se prueban contra la cadena real en LiteSVM (Agave, con el
programa SPL Token real), incluido un fuzzing estructurado verificado paso a paso contra un modelo.

* **Devnet:** `GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi` (sBPF v3, 20 672 bytes, `build/yield_farm.so`,
  SHA-256 `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`)
* **Mainnet (2026-12-17):** `Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk` (ProgramData
  `AoeXu1TCNvMEJRaJwx9yYjHCdPHd1PHeCXZLC9njCJVF`), **upgrade authority: none** (`--final`,
  slot 482693757), 20 672 bytes, hash on-chain verificado idéntico a `build/yield_farm.so`:
  `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`. Evidencia en
  `RESULTADOS - MAINNET.md`; tx de despliegue `2T11pRTB…16x87ss`, tx de revocación `2w7TdL9U…FGKSDin`.
* **Ruta de lanzamiento (2026-12-17): bug bounty Lean Client + Lean Fair Launch** — la verificación
  externa deja de ser una auditoría tradicional y pasa a ser un bug bounty formal en
  [proofs.leanclient.app/bounties](https://proofs.leanclient.app/bounties) (Lean Proof Market:
  proofs en Lean financiados en SOL/$LEAN) y un **Fair Launch** en el
  [Lean Directory](https://proofs.leanclient.app) (pre-publicación del código, recaudación a precio
  único y settlement de liquidez). Fases, propiedades financiadas, términos del fair launch,
  comunicación y riesgos en `LEAN_CLIENT_LAUNCH.md`. Mainnet desplegado el 2026-12-17: Program ID
  `Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk`, authority none, hash `00291c9e…a7185`
  (ver `RESULTADOS - MAINNET.md`); las fases 2–4 (Lean Directory, bounties, fair launch, web)
  quedan pendientes de ejecución con el titular.
* **Listado en Lean Proofs (2026-12-17):**
  https://proofs.leanclient.app/p/Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk — Mainnet,
  «Code matches the Directory», **Frozen** (no upgrade authority recorded), finalized slot
  482,731,736. Smoke test del cliente TS en mainnet (demo + show + verify en verde) en
  `logs/verify-mainnet-smoke.log`.
* **Bounties financiados (2026-12-17, 0.20 SOL cada uno, plazo 30 días hasta 2027-01-16):**
  * Solvencia de recompensas — https://leanclient.app/bounties/7QgEKEsba5VN1GL3qPWdMFFaSJDm13GG45t8fDzSmhCF
  * Solvencia de stake — https://leanclient.app/bounties/dnYd4XGUKc41iEzFHoykBndcWpqBJS8MBFZp9wpitDy
  * Salida garantizada — https://leanclient.app/bounties/BgzLfjrfXbDTMywpScNDXatLGgzTJ7SukL4cArUP2LRd
  Los paquetes exactos y la evidencia están en `bounties/README.md` y `logs/bounty-statements.log`.
  **Resueltos el 2026-12-17**: los tres cerrados y pagados (`released`, 0.19 SOL cada uno al prover
  independiente `AL9R2Sfb…tuzFbMP`), evidencia en `bounties/README.md` y
  `logs/bounty-resolutions.log`. Los proofs son sobre el **modelo Lean** publicado, no sobre el
  bytecode compilado (el binario cuenta con los proofs del repo, fuzz de 1M pasos y smoke test).
* **Fair Launch (Fase 3, ANUNCIADO en mainnet el 2026-12-17 21:15:25 UTC):** token «Yield Lean»
  ($YL, mint `HiSNDd11PM6qh2zPsAaSATzWCyFqhGrRBt96V3pYEV5o`), presale
  `8bKcCjL4S8zQpHa1m4neYUEQjdKtPtw8wrtFAGr7zD2B`, página
  https://leanclient.app/presales/8bKcCjL4S8zQpHa1m4neYUEQjdKtPtw8wrtFAGr7zD2B. Raise 20–50 SOL,
  **límite 1 SOL por wallet** (aplicado on-chain), ventana 2026-12-21 16:00 UTC → 2026-12-28
  16:00 UTC, fee 5 %, settlement Lean AMM v2 con LP bloqueada; mint authority y freeze revocadas.
  `check_presale` 9/9 checks ok; evidencia y siguiente paso (Finalize + primera granja) en
  `FAIR_LAUNCH.md` y `logs/fair-launch-announce.log`.
* **Web (Fase 4, construida 2026-12-17):** sitio estático bilingüe en `site/` (HTML/CSS/JS sin
  dependencias ni wallet), desplegado en GitHub Pages:
  https://aethel369.github.io/solana-yield-farm-lean/ — dirección, mint, presale, hash del build,
  teoremas, bounties resueltos, términos del Fair Launch, primera granja, guía y riesgos.
  Ver `site/README.md` y `FAIR_LAUNCH.md` §7; guía del D-3/D-2 y del Finalize en §4 y §8.
  Cuenta X: https://x.com/Yield_Lean — hilo de lanzamiento listo en `SOCIAL_ANNOUNCEMENT.md`
  (7 tweets ES + 7 EN, ≤280; pendiente de publicación).
* **Congelación para verificación (2026-12-16):** tag firmado **`audit-2`** (sustituye a `audit-1`,
  que queda como archivo histórico; verificado con `git verify-tag audit-1` / `audit-2`). El
  paquete congelado incluye `AUDIT.md`, `AUDIT_PACKAGE.md`, `AUDIT_CONTRACT_SCOPE.md`,
  `DOCUMENT_REVIEW.md`, `THREAT_MODEL.md`, `MAINNET_CHECKLIST.md`, `AUDIT_CONTACT_LOG.md`,
  `logs/reproduce-long-audit2.log` y el guard `AUDIT_CLEARED` en `scripts/finalize.sh`. Anclas de
  confianza: `audit-1` tag object `310adb2fc307ab7e025ffc0cb7891f0935d16365`, commit
  `cbe137f9457bc197212a2341f4cb54f6227eca2b`, árbol `95168631ec379b5cb3a2e9d9b0019039b98c6b47`,
  archivo tar `08e702f74bae58dcd528d9b3e9bf2d8764be300cb84f71caf469d0953000c9c2`; para `audit-2`
  usar `git verify-tag audit-2 && git rev-parse audit-2^{commit} audit-2^{tree}` (los valores van
  en el mensaje firmado del tag) y `./scripts/reproduce.sh --long` sobre ese commit. **No se
  modifica código del binario sin nuevo tag**; cualquier cambio de código posterior exige nuevo tag
  y nueva verificación. Los cambios documentales de la ruta Lean Client se congelan con el tag
  `audit-3` sobre el mismo binario `00291c9e…a7185`.
* **Teoremas:** sin `sorry`; dependencias: sólo los axiomas estándar de Lean (`propext`, `Quot.sound`,
  `Classical.choice`)
* **Otosificación `u64`:** `YieldFarm/Overflow.lean` demuestra que `accW`, `accF`, `owed`, `paid`
  y las dos palabras del acumulador caben en el rango de 64 (y 128 para `acc`) cuando el
  presupuesto y el total caben en `u64`; el invariante incluye `hAcc : acc / S ≤ released`
* **Pruebas:** 102/102 en LiteSVM: casos deterministas (borde de desbordamiento a `u64::MAX`, rechazo
  de extensiones peligrosas de Token-2022 con `Custom(7)` y camino de éxito real con mints
  Token-2022 + MetadataPointer), y fuzzing estructurado sobre 6 perfiles de granja con saldos de token
  y errores de CPI verificados; carreras registradas de 100 000 (semillas 1 y 2) y 1 000 000 de pasos
  (semilla 7) sin discrepancias (ver `logs/` y `RESULTADOS.md`).
* **Política Token-2022 demostrada en Lean:** `YieldFarm/TokenPolicy.lean` extrae el filtro a un
  parser puro (`mintExtsOK : Nat → List UInt8 → Bool`) y demuestra
  `mintExtsOK_rejects_dangerous` (si el TLV alcanza una extensión fuera de 18–23, devuelve `false`),
  `mintExtsOK_accepts_safe` y ejemplos (1, 6, 10, 12, 14, 15 → `false`; 18..23 → `true`); el programa
  usa el predicado puro `allowedExt` en cada entrada (`badMint = Custom(7)`); además
  `mintExtsOK_short`/`mintExtsOK_overshoot` cubren truncamiento y saltos de longitud,
  `mintExts_fuel_bound` formaliza el límite de combustible (`k+1` para `k` entradas + terminador),
  y `YieldFarm/TokenPolicyRefines.lean` cierra el bucle completo:
  `mintExts_reads_exactly_tlv` / `mintExts_166_reads_exactly_tlv` demuestran que
  `Program.mintExts` acepta sii `mintExtsOK` acepta el corte de memoria `bytesAt s d off len`
  (bajo `len + 70000 < 2^64` y `off + 4 < 2^64`), sin cambiar el estado. Censo propio (`scripts/token2022_census.cjs`,
  `logs/token2022-mainnet-census.json`): la lista blanca 18–23 acepta 271 de 2 532 mints Token-2022
  verificados de Jupiter (10,7 %); el censo extendido de configuraciones muestra que sólo 4 de los
  2 261 rechazados (0,18 %) tienen todas sus extensiones peligrosas inertes hoy (1 inmutable), así
  que ampliar a "configuración inerte" añadiría sólo 4 mints (275 = 10,9 %). **Decisión
  (2026-12-16): mantener la whitelist estricta 18–23** (token SPL clásico o Token-2022 con
  metadatos/grupos), documentada en `THREAT_MODEL.md` §4 y en el alcance de auditoría `AUDIT.md` §13
* **Refinamiento parcial de `accrue` (intento):** `YieldFarm/AccrueRefines.lean` demuestra en Lean
  las dos ramas tempranas de `Program.accrue` (`accrue_early_le_last`: `t ≤ last`;
  `accrue_empty_total`: `total = 0`) contra la función pura `Model.accrue`; la rama general
  (mulDiv/checkedAdd de 128 bits) y el refinamiento bytecode siguen abiertos (ver `AUDIT.md` §12)
* **Criterio de aceptación:** 0 discrepancias en ≥1 000 000 de pasos con los 6 perfiles y semillas
  fijas (`STEPS=1000000 SEED=7`); cualquier discrepancia invalida el binario. El fuzz es determinista
  para cada `(STEPS, SEED)` salvo las direcciones aleatorias de las cuentas, que no afectan a la
  semántica comprobada
* **Reproducibilidad:** `SHA256SUMS`, `scripts/reproduce.sh`, `Dockerfile` con toolchain fijada y
  `logs/` versionados; el hash reconstruido coincide con el `.so` de devnet
* **Cliente y auditoría:** `clients/ts/` (cliente TypeScript + guía, con `verify <farm>` que
  reconstruye las invariantes on-chain para todas las posiciones y `demo` / `demo-active` probados
  en devnet con posiciones activas), `AUDIT.md` (paquete de auditoría con comandos de
  re-verificación) y `THREAT_MODEL.md` (análisis vector por vector)
* Licencia: Apache-2.0 (ver `NOTICE` para atribución del diseño)

## Qué es una granja

Cualquiera **abre** una granja para un token de stake y un token de recompensa (SPL Token o Token-2022)
depositando todo el presupuesto de recompensas: una tasa `rate` por slot entre el slot `start` y el slot
`stop`. Desde entonces no hay owner, no hay pausa, no hay comisión y ningún parámetro cambia
(`params_immutable`). Una granja tiene dos cuentas de token, el **stake vault** y el **reward vault**, ambas
propiedad de la autoridad PDA `["farm", farm, bump]`: sólo el programa puede firmar por ella. Cada staker
tiene una cuenta **posición**.

| # | Instrucción | Datos | Qué hace |
|---|---|---|---|
| 0 | `InitializeFarm` | `0`, bump, rate, start, stop | crea la granja, comprueba sus dos vaults y pasa todo el presupuesto `rate·(stop−start)` del fundador al reward vault |
| 1 | `Deposit` | `1`, amount | lleva el calendario hasta ahora, liquida la posición y toma `amount` del usuario al stake vault |
| 2 | `Withdraw` | `2`, amount | lleva el calendario hasta ahora, liquida las recompensas de la posición (no se pierden) y devuelve `amount ≤ stake` |
| 3 | `Harvest` | `3` | lleva el calendario de la granja hasta ahora; permisionless, una sola cuenta (`farm`) |
| 4 | `ClaimRewards` | `4` | liquida y paga a la posición lo que se le debe desde el reward vault |
| 5 | `EmergencyExit` | `5` | devuelve todo el stake de la posición sin calcular recompensas |

### Contabilidad

`acc` es la recompensa acumulada por unidad en stake en punto fijo `1/(2⁶⁴−1)`; se guarda en dos palabras
(`acc = accW·S + accF`, `S = 2⁶⁴−1`). Llevar el calendario hasta el slot `t = min(now, stop)` añade
`⌊rate·(t−last)·S / total⌋ / S` a `acc` (si `total = 0` sólo avanza `last`). Una posición gana
`⌊amount·(acc − mark) / S⌋`. Todos los redondeos son a favor del vault. La recompensa liberada mientras
nadie está en stake no es de nadie y se queda en el reward vault, a disposición de nadie.

### Cuentas

Farm (`152` bytes, propiedad del programa, la firma quien la abre):

| offset | tamaño | campo |
|---|---|---|
| 0 | 8 | magic `"YFARM001"` |
| 8 | 1 | bump de la autoridad |
| 16 | 32 | stake vault |
| 48 | 32 | reward vault |
| 80 | 8 | rate (unidades de recompensa por slot) |
| 88 | 8 | start |
| 96 | 8 | stop |
| 104 | 8 | reservado |
| 112 | 8 | last (slot hasta el que está contabilizado el calendario) |
| 120 | 16 | acc: fracción (`1/S`) + parte entera |
| 136 | 8 | total en stake |
| 144 | 8 | paid |

Position (`104` bytes, propiedad del programa, la crea el usuario): magic `"YFPOS001"` (0..8), farm (8..40),
owner (40..72), amount (72..80), mark (80..96: fracción, entera), rewards liquidados y no pagados (96..104).

Todas las instrucciones salvo `Harvest` toman **ocho cuentas distintas** (ninguna repetida):

* `InitializeFarm`: farm (S,W), funder (S), cuenta de token del funder (W), reward vault (W), reward mint,
  autoridad, token program, stake vault
* `Deposit`: farm (W), position (W; firma si es nueva), user (S), cuenta de stake del user (W), stake vault (W),
  stake mint, autoridad (sin uso), token program
* `Withdraw` / `EmergencyExit`: farm (W), position (W), user (S), cuenta de stake del user (W), stake vault (W),
  stake mint, autoridad, token program
* `ClaimRewards`: farm (W), position (W), user (S), cuenta de recompensa del user (W), reward vault (W),
  reward mint, autoridad, token program
* `Harvest`: sólo farm (W)

### Errores propios (`Custom(n)`)

| n | error | cuándo |
|---|---|---|
| 1 | wrongVault | el vault pasado no es el de la granja |
| 2 | wrongFarm | la posición es de otra granja |
| 3 | wrongOwner | la posición es de otro usuario |
| 4 | badSchedule | `InitializeFarm`: start pasado, `stop ≤ start`, o presupuesto `rate·(stop−start) = 0` |
| 5 | badVault | un vault no es una cuenta de token limpia de la autoridad (o los dos vaults coinciden) |
| 6 | authSigned | la autoridad firmó la transacción de apertura |
| 7 | badMint | mint Token-2022 con una extensión fuera de las seis permitidas (tipos 18–23: metadatos/grupos) |
| 8 | notOwner | la cuenta de token de origen no es del firmante |
| 9 | overWithdraw | `Withdraw` con `amount > stake` |

Los errores de runtime de Solana usan los códigos estándar (`IllegalOwner`, `InvalidAccountData`,
`MissingRequiredSignature`, `InvalidInstructionData`, `NotEnoughAccountKeys`, …).

## Qué se demuestra (`YieldFarm/Theorems.lean`)

El modelo `YieldFarm/Model.lean` es la contabilidad del programa en `Nat` (sin desbordamientos), y cada
instrucción del programa es una función allí (`openFarm`, `accrue`/`harvest`, `deposit`, `withdraw`, `claim`,
`emergencyExit`, `openPosition`). `Reach` es el conjunto de estados alcanzables desde una apertura válida
con cualquier secuencia de pasos en cualquier slot (el reloj puede retroceder: `accrue` lo ignora).

* **`reach_rewards_bounded`**: en todo estado alcanzable, `paid + Σ owed ≤ budget = rate·(stop − start)`.
  Nunca se debe ni se puede cobrar más que el presupuesto. Sale del invariante `hLedger`:
  `S·(paid + Σrewards) + Σ amount·(acc − mark) ≤ S·released`.
* **`reach_solvent_rewards`**: `Σ owed ≤ rewardVault`: el reward vault cubre todo lo debido.
* **`reach_solvent_stake`**: `Σ amount ≤ stakeVault` (de hecho son iguales).
* **`reach_inv`**: todo estado alcanzable cumple `Inv`; `inv_accrue`, `inv_deposit`, `inv_withdraw`,
  `inv_claim`, `inv_emergencyExit`, `inv_openPosition` prueban que cada instrucción, con cualquier parámetro
  y en cualquier slot, lo conserva.
* **`withdraw_succeeds`**: en un estado alcanzable, `Withdraw amt` con `amt ≤ stake` siempre tiene éxito.
* **`withdraw_settles`**: `Withdraw` baja stake y total exactamente `amt` y liquida las recompensas
  (`mark := acc`, lo ganado queda en `rewards`): retirar no quema lo ganado.
* **`claim_twice_second_zero`**: reclamar dos veces en el mismo slot paga `due` y después `0`.
* **`exit_always_succeeds`**, **`exit_pays_stake`**: `EmergencyExit` tiene éxito para todo índice válido,
  devuelve exactamente el stake, lo deja a cero, y no toca `acc`, `last`, `paid` ni `rewards`: no depende de
  la lógica de recompensas.
* **`params_immutable`**: ninguna instrucción cambia `rate`, `start`, `stop` (ni el presupuesto).
* **`harvest_fields`**, **`accrue_acc_ge`**, **`accrue_idem`**: `Harvest` no mueve stake, pagos ni vaults;
  `acc` sólo sube; dos `Harvest` en el mismo slot equivalen a uno.
* **`fixed_point_step`**, **`fixed_point_frac_lt`**: la suma en dos palabras del acumulador del programa es
  exactamente `⌊r·S/total⌋` y la fracción queda canónica (`< S`).
* **`earned_split`**, `earned_mono_amount`, `earned_mono_acc`: lo ganado en un tramo está acotado por
  `amount·Δ/S + 1` (proporcional al stake, redondeado hacia abajo a favor del vault) y es monótono en
  `amount` y en `acc`.

`#print axioms` de los teoremas principales: sólo `propext`, `Quot.sound` y `Classical.choice`.

### Qué no se demuestra

* El modelo `Model.lean` refleja el programa **a mano**; no hay prueba de que el bytecode compilado refine al
  modelo (el proyector de lean-solana-kit todavía no cubre programas de este tamaño: `lsk prove` diría
  `bytecode: NOT PROVEN`). Lo que sí hay es la prueba en LiteSVM: el programa compilado coincide con el
  modelo tras 1 000 000 de pasos de fuzzing estructurado y en el borde de `u64::MAX`.
* Que `mulDiv64`/`checkedMul64` del Kit no desborden en los casos del modelo (aritmética de 64 bits con
  redondeo a favor del vault); los tests cubren los caminos normales y de redondeo.
* Riesgos de mercado, de los mints (congelación, transfer hooks), ni de las extensiones de Token-2022
  permitidas: una prueba formal no es una auditoría.

**Comunicación honesta del waiver (ruta Lean Client):** «Lean Farm está formalmente verificado en
Lean 4, con teoremas de solvencia, conservación e inmutabilidad; el binario es reproducible y no
tiene admin ni upgrade authority. La verificación externa se realiza mediante bug bounty formal en
Lean Client (proofs.leanclient.app/bounties) y el lanzamiento se hace vía Lean Fair Launch. No ha
habido una auditoría externa tradicional.» Evitar «auditado» sin matiz y «100 % seguro».

## Pruebas en LiteSVM

`tests/` ejecuta `build/yield_farm.so` en LiteSVM (el runtime de Agave, con el programa SPL Token real),
incluida la creación de cuentas vía la transacción del sistema y el ATA de referencia:

* apertura: registro, movimiento del presupuesto, negativas (reabrir, presupuesto 0, start pasado,
  `stop ≤ start`, firmas);
* depósito, depósito adicional, claim (pago exacto), segundo claim en el mismo slot (paga 0), retiro parcial
  (stake de vuelta, recompensas conservadas), harvest (una cuenta, idempotente, no mueve fondos), salida
  de emergencia (devuelve el stake) — cada paso comparado con el modelo;
* rechazos: sobre-retiro (`Custom(9)`), usuario que no es el dueño (`Custom(3)`), firma ausente, vault
  equivocado (`Custom(1)`), posición sin inicializar, posición de otra granja (`Custom(2)`), instrucción
  desconocida y datos de longitud incorrecta (`InvalidInstructionData`), harvest mal formado;
* granja sin nadie en stake: harvest avanza `last` sin cambiar `acc`; el primero que entra sólo cobra lo
  ganado desde que entró;
* borde de desbordamiento determinista: granja con `rate = 2^32−1` y `stop − start = 2^32−1` (presupuesto
  máximo que cabe en `u64`), `total = 1`, `harvest` a mitad del calendario y `claim` al final: el acumulador
  llega a `acc = (0, presupuesto)`, el usuario cobra exactamente `(2^32−1)² = 18 446 744 065 119 617 025` y
  el reward vault queda a 0;
* Token-2022 (rechazo): `InitializeFarm` rechaza un `reward_mint` con extensión TransferHook (tipo 14)
  con `Custom(7)` (`badMint`); `ClaimRewards` rechaza los tipos 1 (transfer fee), 6, 10, 12 (permanent
  delegate), 14 y 15 con `Custom(7)`; el tipo 18 (metadata pointer) pasa el filtro. `checkToken`/`mintExts`
  sólo admiten los tipos 18–23 (metadatos/grupos); cualquier extensión que altere transferencias o dé
  poderes de delegado/congelación se rechaza en toda instrucción que recibe el mint;
* Token-2022 (camino de éxito real): con mints Token-2022 reales creados en LiteSVM con extensión
  MetadataPointer (tipo 18) inicializada, `InitializeFarm`, `Deposit` (1000), `ClaimRewards` (100 000 =
  1000/slot × 100 slots) y `Withdraw` (1000) completan por la CPI real de Token-2022 de LiteSVM;
* fuzzing estructurado con **CPI y saldos de token** (`MODE=fuzz`, por defecto; `STEPS=3000`, `SEED`):
  6 granjas con perfiles distintos (`normal`, `largo`, `presupuesto~u64::MAX`, `rate_alto_1_slot`,
  `total_minimo_rate_max`, `total~u64::MAX`). El modelo diferencial lleva ahora el saldo de stake y de
  recompensas de cada usuario además del estado de la granja. En cada paso el slot se elige entre aristas
  (`start−1`, `start`, `start+1`, `end−1`, `end`, `end+1`, `last`, saltos pequeños y grandes, sin
  retroceder) y la operación entre depósito (posición nueva, posición existente, segundo dueño con
  posición propia), retiro, claim, salida de emergencia y harvest. Las cantidades de retiro toman aristas
  (`0`, `1`, `2`, `stake/2`, `stake±1`, `total`, `total+1`, `u64::MAX`, aleatorio) y las de depósito
  aristas (`0`, `1`, `2`, `3`, `2^20`, `2^40`, `2^60`, `total±1`, `saldo/2`, `saldo`, `saldo±1`,
  `u64::MAX`, aleatorio) **sin acotar por el saldo**: si `amount > saldo`, la CPI a SPL Token falla y se
  exige el error concreto (`Custom(1)` = `InsufficientFunds`) sin cambio de estado; los desbordamientos de
  `checkedAdd` exigen `ArithmeticOverflow`; el sobre-retiro exige `Custom(9)`. Tras cada paso: registro de
  la cadena == modelo, `stake vault == total == Σ amounts`, `reward vault ≥ Σ owed`,
  `paid + Σ owed ≤ budget`, `reward vault + paid == budget`, saldos de stake y recompensas del actor
  tocado == modelo, y la cadena acepta exactamente cuando el modelo acepta; al final se comprueban los
  saldos de token de todos los actores. El resumen imprime por perfil las operaciones aceptadas/total y
  los picos de `accW`, `total` y `paid`. `MODE=uniform` conserva la ejecución aleatoria uniforme de la
  ronda anterior.

**Criterio de aceptación:** 0 discrepancias en ≥1 000 000 de pasos con los 6 perfiles y semillas fijas
(`STEPS=1000000 SEED=7`); cualquier discrepancia invalida el binario. El fuzz es determinista para un
`(STEPS, SEED)` dado salvo las direcciones aleatorias de las cuentas (que no afectan a la semántica
comprobada).

```
102 ok, 0 fallos
```

## Compilar y ejecutar

Requisitos: Linux x86-64, `elan` con Lean 4.36 (`lean-toolchain`), Rust 1.97+ (para las pruebas), Node 18+
(sólo para `lsk`). El compilador `lean-svm` viene como dependencia de Lake del Kit.

```sh
export PATH="$HOME/.elan/bin:$PATH"
make            # build/yield_farm.so  (Lean -> sBPF v3)
make test       # pruebas en LiteSVM (STEPS= SEED= MODE=fuzz|uniform)
make check      # fuzz estructurado de 20 000 pasos con semillas 1 y 7
make proofs     # lake build (programa + modelo + teoremas) y #print axioms
make reproduce  # build limpio + hash + proofs + test; logs en logs/ (scripts/reproduce.sh)
make reproduce-long  # idem + 100 000 pasos (semillas 1 y 2) y 1 000 000 pasos (semilla 7)
make deploy     # imprime los comandos de despliegue a devnet (no ejecuta nada)
scripts/finalize.sh --dry-run   # verifica hash local/desplegado/firmante y muestra el comando --final
scripts/finalize.sh --execute   # ejecuta --final (inmutable para siempre; con waiver AUDIT_CLEARED y --payer)
scripts/finalize.sh --execute --cluster mainnet --program-id Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk \
  --program-key keys/mainnet-yield_farm-keypair.json --payer D1fmKWxHoFjmVDxZxgyNbNmeyQfSY1Z4t6cs2R7a2Ga7

# entorno fijado en contenedor (Lean 4.36.0, rustc/cargo 1.100.1, deps fijadas por lake-manifest/Cargo.lock)
docker build -t yield-farm-repro .
docker run --rm yield-farm-repro sha256sum build/yield_farm.so
```

Lenguaje de las pruebas y de la documentación: español. Nombres de código: inglés.

## Reproducibilidad

* `SHA256SUMS` fija el hash del binario: `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`.
* `scripts/reproduce.sh` (o `make reproduce`) borra `build/`, reconstruye con `make`, comprueba
  `sha256sum -c SHA256SUMS`, reejecuta `make proofs` y las pruebas LiteSVM, y guarda todas las salidas
  reales en `logs/` (`toolchain.log`, `build.log`, `sha256.log`, `proofs.log`, `tests.log`). Con `--long`
  (o `make reproduce-long`) repite además las carreras de fuzz de 100 000 pasos (semillas 1 y 2) y
  1 000 000 pasos (semilla 7) en `logs/fuzz-*.log`.
* `Dockerfile` **multi-stage** fija Debian bookworm + Lean 4.36.0 (elan) + rustc/cargo 1.100.1
  (rustup): la etapa `build` pre-descarga y compila las dependencias fijadas (`lake build Kit` +
  `lean-svm`) antes de copiar el código, y usa `--mount=type=cache` de BuildKit para `.lake`,
  `tests/target` y los registros de cargo; la etapa `artifact` copia sólo `build/yield_farm.so`,
  `logs/`, `SHA256SUMS` y documentación. Verificado con Docker buildx en este equipo:
  `docker buildx build --load --progress=plain -t yield-farm-repro .` terminó con exit 0 y
  `docker run --rm yield-farm-repro sha256sum build/yield_farm.so` dio
  `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`
  (`logs/docker-buildx-102-cache.log` es el build con caché — 41 min la primera vez; una segunda
  ejecución tras cambiar el código reutilizó las capas y cachés: `#15 DONE 42.8s` en
  `logs/docker-buildx-102-cache2.log`; `logs/docker-buildx-102.log` es el build multi-stage sin
  caché, y `logs/docker-buildx.log` el del binario anterior de 20 656 bytes).
* `logs/` versiona la salida de la última reproducción registrada; el hash reconstruido coincide byte a
  byte con `build/yield_farm.so` y con el binario desplegado en devnet (ver `RESULTADOS.md`).

## Estructura

```
YieldFarm/Program.lean    el programa on-chain (sBPF v3)
YieldFarm/Model.lean      el modelo matemático en Nat
YieldFarm/Theorems.lean   los teoremas y sus pruebas
YieldFarm/Overflow.lean   cotas de 64 bits del acumulador y la contabilidad
YieldFarm/TokenPolicy.lean parser puro del TLV Token-2022 + teoremas de rechazo/aceptación
YieldFarm/TokenPolicyRefines.lean lemas readU16 ↔ tlvType (refinamiento de lectura)
YieldFarm/AccrueRefines.lean  refinamiento parcial de accrue (ramas tempranas)
YieldFarm.lean            importa los módulos
tests/                    LiteSVM (Rust): pruebas + modelo diferencial + fuzzing estructurado (CPI)
scripts/axioms.lean       #print axioms de los teoremas principales
scripts/reproduce.sh      build limpio + hash + proofs + test (y carreras largas con --long)
scripts/finalize.sh       --final con verificación de hash; dry-run por defecto, --execute para ejecutar
scripts/token2022_census.cjs  censo reproducible de extensiones de mints Token-2022 (Jupiter + RPC)
AUDIT_PACKAGE.md           paquete de evidencia para la verificación externa (hash, comandos, axiomas, gaps, bounty)
AUDIT_CONTRACT_SCOPE.md    alcance de la verificación externa (bug bounty Lean Client, fair launch, gaps, criterio de cierre)
LEAN_CLIENT_LAUNCH.md      ruta de lanzamiento: fases, bounty (propiedades y montos), fair launch, web y comunicación
DOCUMENT_REVIEW.md         revisión interna de consistencia documental pre-auditoría
MAINNET_CHECKLIST.md       ceremonial de despliegue inmutable (ruta bug bounty + fair launch, wallet pagadora)
AUDIT_CONTACT_LOG.md       registro de envío/respuesta del paquete y cambio de ruta a Lean Client
RESULTADOS - MAINNET.md    evidencia del despliegue inmutable en mainnet (hashes, authority none, txs)
bounties/                  paquetes exactos de los 3 enunciados financiados en Lean Proof Market y sus URLs
FAIR_LAUNCH.md             Fase 3: términos del Fair Launch, ensayo devnet, secuencia mainnet, anuncio y primera granja
site/                      web estática de Yield Lean (HTML/CSS/JS, ES/EN), sin build ni wallet
SOCIAL_ANNOUNCEMENT.md     hilo de anuncio para X (@Yield_Lean), ES y EN, con todos los matices
.github/workflows/freeze.yml CI que exige que main esté en un tag audit-*
Dockerfile                entorno fijado (Lean 4.36.0, rustc/cargo 1.100.1) que ejecuta reproduce.sh
SHA256SUMS                hash esperado de build/yield_farm.so
logs/                     salidas reales (build, proofs, tests, fuzz, buildx, finalize, TS en devnet)
clients/ts/               cliente TypeScript + guía de usuario (demo probado en devnet)
AUDIT.md                  paquete de auditoría (teoremas, límites, vectores económicos)
THREAT_MODEL.md           análisis de cada vector: ¿aplica?, por qué, mitigación y evidencia
build/yield_farm.so       el binario compilado (20 672 bytes)
```

## Cómo usar la granja desde un cliente

Los clientes generan las cuentas así:

* autoridad: `find_program_address(["farm", farm], program_id)`
* farm: `Keypair::new()`, cuenta de 152 bytes propiedad del programa (creada antes con `SystemProgram::create_account`)
* position: `Keypair::new()`, cuenta de 104 bytes propiedad del programa
* vaults: cuentas de token del mint correspondiente con dueño `autoridad` (SPL Token o Token-2022)
* datos de cada instrucción: los de la tabla de arriba, enteros `u64` little-endian

Ver `clients/ts/` (cliente TypeScript con `demo` probado en devnet y guía paso a paso) y
`tests/src/main.rs` (cliente Rust mínimo de cada instrucción).

## Licencia

Apache-2.0. Ver `NOTICE` para la atribución del diseño a Lean Client y las dependencias del Kit y lean-svm.
