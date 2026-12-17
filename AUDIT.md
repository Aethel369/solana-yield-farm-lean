# Paquete de auditoría — YieldFarm (plataforma de yield farming en Lean 4 para Solana)

Fecha: 2026-12-15 (nota de ruta 2026-12-17). Repo: https://github.com/Aethel369/solana-yield-farm-lean.
Este documento describe el binario y el protocolo y enumera qué se demuestra, qué no, y qué
evidencia empírica existe. La ruta de verificación externa vigente es el bug bounty en Lean Client
(bug bounty + fair launch, `LEAN_CLIENT_LAUNCH.md`), no una auditoría externa tradicional; las
menciones a «auditor» se leen como «verificador independiente / quien tome el bounty».

## 1. Artefacto a auditar

| Dato | Valor |
|---|---|
| Programa (devnet) | `GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi` |
| Binario | `build/yield_farm.so`, 20 672 bytes, sBPF v3 (ELF64) |
| SHA-256 | `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185` |
| Loader | `BPFLoaderUpgradeab1e11111111111111111111111` |
| ProgramData (devnet) | `6pb4KqPeQHjVpRd5JV87D4pXkX13awZ3KYgQDGr5A1NX` |
| Upgrade authority (devnet) | `2n6a2sv67QWaCteydvsAfQEHfPriYQepTCTg9XcdH9Tq` |
| Licencia | Apache-2.0 (atribución de diseño en `NOTICE`) |

El binario desplegado en devnet coincide byte a byte con `build/yield_farm.so`
(`logs/sha256.log`, sección 6 de `RESULTADOS.md`).

### Fuente

| Archivo | Contenido |
|---|---|
| `YieldFarm/Program.lean` | programa on-chain (instrucciones 0–5), ~470 líneas |
| `YieldFarm/Model.lean` | modelo matemático en `Nat` (sin desbordamientos) |
| `YieldFarm/Theorems.lean` | invariantes y teoremas de corrección |
| `YieldFarm/Overflow.lean` | cotas de 64 bits (otosificación) del acumulador y contabilidad |
| `tests/src/main.rs` | arnés LiteSVM (Agave + SPL Token real), modelo diferencial y fuzzing |
| `build/yield_farm.so` | binario compilado |
| `Dockerfile` | entorno fijado para reconstruir el binario |
| `scripts/reproduce.sh`, `SHA256SUMS`, `logs/` | reproducción y evidencia |

### Entorno de build

`logs/toolchain.log`:

```
Lean (version 4.36.0, x86_64-unknown-linux-gnu, commit 611c117bfaf7b7ae1cfcf246ce6fba31e8f509e9, Release)
cargo 1.100.1 (3acc79c0c 2026-11-05)
rustc 1.100.1 (20ddd0171 2026-11-25)
sha256sum (GNU coreutils) 9.12
```

Dependencias Lean fijadas: `lake-manifest.json` (`lean-solana-kit` rev
`490190a5da8e195a93a172203863c15a6e5abf7f` = v0.2.0; `lean-svm` rev
`0b534f9df7dbb53c39579a1c89f827b26ae20e42`). Dependencias Rust fijadas: `tests/Cargo.lock`.
El `Dockerfile` fija Lean 4.36.0 (elan), rustc/cargo 1.100.1 (rustup), Debian bookworm y
reproduce con `scripts/reproduce.sh`.

## 2. Diseño en una página

* **Instrucciones:** `InitializeFarm(0)`, `Deposit(1)`, `Withdraw(2)`, `Harvest(3)`,
  `ClaimRewards(4)`, `EmergencyExit(5)`.
* **Sin admin:** no hay owner, pausa, comisión ni instrucción que cambie parámetros. Los
  parámetros (`rate`, `start`, `stop`) y el presupuesto `rate·(stop−start)` quedan fijados al abrir.
* **Custodia:** dos vaults SPL Token (stake y reward), ambos con autoridad PDA `["farm", farm]`;
  sólo el programa firma por ella. Los fondos no salen a ninguna otra cuenta.
* **Recompensas:** acumulador en punto fijo `1/(2^64−1)` en dos palabras (`acc = accW·S + accF`,
  `S = 2^64−1`). Llevar el calendario al slot `t = min(now, stop)` añade
  `⌊rate·(t−last)·S/total⌋ / S` si `total > 0`. Cada posición gana `⌊amount·(acc−mark)/S⌋`. Todos
  los redondeos son a favor del vault. Lo liberado sin nadie en stake no es de nadie.
* **Salida:** `EmergencyExit` devuelve el stake exacto sin tocar el calendario, pagos ni
  recompensas liquidadas; `Withdraw` liquida recompensas antes de devolver `amount ≤ stake`.

## 3. Qué se demuestra (kernel de Lean, sin `sorry`)

Los teoremas viven en `YieldFarm/Theorems.lean` y `YieldFarm/Overflow.lean`. Dependencias de
axiomas (`#print axioms`, `scripts/axioms.lean`, `logs/proofs.log`): sólo los estándar
(`propext`, `Quot.sound`, `Classical.choice` según el teorema). Modelo en `Nat`, sin `u64` ni
overflow.

### Invariante y flujo

| Teorema | Qué garantiza |
|---|---|
| `inv_accrue`, `harvest_fields`, `accrue_acc_ge`, `accrue_idem` | `Harvest`/avance de calendario conserva el invariante; `acc` no baja, es idempotente en el mismo slot, y no mueve stake, pagos ni vaults |
| `inv_deposit`, `inv_openPosition` | `Deposit` y la apertura de posición conservan el invariante |
| `inv_withdraw` | `Withdraw` conserva el invariante |
| `inv_claim` | `ClaimRewards` conserva el invariante |
| `inv_emergencyExit` | `EmergencyExit` conserva el invariante |
| `reach_inv` | **Todo estado alcanzable** desde una apertura válida, con cualquier secuencia de instrucciones y cualquier slot (el reloj puede retroceder), cumple el invariante completo: `total = Σ amounts = stakeVault`; `rewardVault + paid = budget`; `mark ≤ acc`; `start ≤ last ≤ stop`; cota de reclamaciones `S·(paid + Σrewards) + Σ amount·(acc−mark) ≤ S·released`; y `acc/S ≤ released` |

### Presupuesto, solvencia y salida

| Teorema | Qué garantiza |
|---|---|
| `reach_rewards_bounded` | En todo estado alcanzable, `paid + Σ owed ≤ budget = rate·(stop−start)`. Nunca se puede cobrar más que el presupuesto |
| `reach_solvent_rewards` | `Σ owed ≤ rewardVault` (el vault de recompensas cubre todo lo debido) |
| `reach_solvent_stake` | `Σ amount ≤ stakeVault` (de hecho, igualdad) |
| `withdraw_succeeds` | En estado alcanzable, `Withdraw amt` con `amt ≤ stake` siempre tiene éxito |
| `withdraw_settles` | `Withdraw` baja `stake` y `total` exactamente en `amt`, pone `mark := acc`, y conserva las recompensas liquidadas |
| `exit_always_succeeds`, `exit_pays_stake` | `EmergencyExit` siempre tiene éxito para un índice válido, devuelve exactamente el stake, deja `amount = 0` y no toca `acc`, `last`, `paid` ni `rewards` |
| `claim_twice_second_zero` | Reclamar dos veces en el mismo slot paga `due` y luego `0` |
| `params_immutable` | Ninguna instrucción cambia `rate`, `start`, `stop` ni el presupuesto |

### Política Token-2022 (`YieldFarm/TokenPolicy.lean`)

| Teorema | Qué garantiza |
|---|---|
| `mintExtsOK_rejects_dangerous` | Si el TLV del mint (bytes, sin la cabecera de 166) alcanza una entrada con tipo fuera de 18..23 siguiendo el mismo recorrido que `mintExts`, el parser puro devuelve `false` (no depende de ningún axioma) |
| `mintExtsOK_accepts_safe` | Si todas las entradas alcanzadas son de tipo 18..23 y el cursor termina o quedan <4 bytes antes de agotar el combustible, devuelve `true` (sólo `propext`) |
| `mintExtsOK_short` | Menos de 4 bytes restantes (`len < off+4` en el programa) y combustible positivo → `true` (truncamiento) |
| `mintExtsOK_overshoot` | Entrada permitida con `l ≥ rest.length` y combustible ≥ 2 → `true` (el paso siguiente ve `[]`, como `len < off'+4`) |
| `TokenPolicyRefines.readU16_toNat_tlvType` / `readU16_eq_tlvType_mem` | `SvmState.readU16` es exactamente el u16 little-endian de `tlvType` sobre `s.mem a`, `s.mem (a+1)` (sólo `propext`, `Quot.sound`) |
| `TokenPolicy.mintExtsOK_fuel_bound` / `mintExts_fuel_bound` | Con combustible `k+1` se aceptan `k` entradas permitidas seguidas de terminador; con combustible `k` se rechaza (el chequeo `fuel = 0` va antes que `len < off+4`) |
| `TokenPolicyRefines.mintExts_reads_exactly_tlv` | **Cierre del bucle:** bajo `len + 70000 < 2^64` y `off + 4 < 2^64` (sin desbordamiento UInt64), `Program.mintExts d len off fuel s` = `.ok () s` sii `mintExtsOK fuel.toNat (bytesAt s d off.toNat len.toNat)` y `.err E.badMint s` si no; el estado no cambia (`propext`, `Classical.choice`, `Quot.sound`) |
| `TokenPolicyRefines.mintExts_166_reads_exactly_tlv` | Instancia de `checkToken`: `mintExts dataPtr len 166 8` con las mismas garantías |
| ejemplos `decide` | tipos 1, 6, 10, 12, 14, 15 → `false`; tipos 18..23 → `true`; tipo 14 tras una entrada 18 → `false` |

`Program.mintExts` usa el predicado puro `TokenPolicy.allowedExt` en cada entrada (el binario
nuevo, 20 672 bytes, se compila con él). **La correspondencia completa está demostrada en Lean**
(`TokenPolicyRefines.mintExts_reads_exactly_tlv` y la instancia de `checkToken`
`mintExts_166_reads_exactly_tlv`): `Program.mintExts` devuelve `.ok () s` exactamente cuando
`mintExtsOK fuel.toNat (bytesAt s d off.toNat len.toNat)` acepta el corte de memoria
`bytesAt s d off len = [s.mem (d+off), …]`, y `.err E.badMint s` cuando rechaza, sin modificar `s`.
Las cotas de la demostración (`len.toNat + 70000 < 2^64`, `off.toNat + 4 < 2^64`) se cumplen para
cualquier cuenta de Solana real (los datos de cuenta están muy por debajo de `2^64 - 70000`).

**Correspondencia `SolanaM` ↔ `TokenPolicy`: argumento informal.** `checkToken` llama a
`mintExts mint.dataPtr len 166 8` (offset 166 = tras la cabecera de 166 bytes del mint Token-2022:
82 de estado base + relleno + byte de AccountType en 165; el TLV empieza en 166). En cada paso el
bucle:
1. si `fuel = 0` falla con `badMint` → `mintExtsOK 0 _ = false`;
2. si `len < off + 4` termina con éxito → los patrones `[]`, `[_]`, `[_, _]`, `[_, _, _]` de
   `mintExtsOK` (menos de 4 bytes restantes) devuelven `true`;
3. lee `t` con `loadU16 d off` (dos bytes little-endian) → `tlvType b0 b1 = b0.toNat + 256*b1.toNat`;
   si `t = 0` termina con éxito → `mintExtsOK` devuelve `true` en la rama `t = 0`;
4. si `18 ≤ t ≤ 23` lee `l` con `loadU16 d (off+2)` y recurre a `off + 4 + l` con `fuel - 1`
   → `tlvLen b2 b3` y `mintExtsOK fuel (rest.drop l)`. Si `l` salta más allá de `len`, el bucle
   siguiente ve `len < off' + 4` y acepta; `List.drop` de una lista más corta da `[]` y
   `mintExtsOK fuel [] = true` (si `fuel ≥ 1`; si se agotó el combustible, ambos rechazan).
   **Ojo con el orden de los chequeos**: `mintExts` comprueba `fuel = 0` *antes* que
   `len < off + 4` (y `mintExtsOK 0 _ = false`), así que con combustible inicial 8 se aceptan como
   mucho 7 entradas permitidas seguidas de terminador/`len < off+4`; 8 entradas permitidas fallan.
   El truncamiento de la última entrada (`len - off < 4`) lo cubre `mintExtsOK_short`, y el salto de
   `l` más allá de los bytes restantes lo cubre `mintExtsOK_overshoot` (requiere combustible ≥ 2:
   uno para la entrada y otro para la llamada siguiente con `[]`; si el salto consume el último
   combustible, ambos caminos fallan con `badMint`).
5. en otro caso falla con `badMint` → `mintExtsOK` devuelve `false`.
**Cierre formal (2026-12-16).** El lema `mintExts_reads_exactly_tlv` demuestra esta
correspondencia completa por inducción fuerte sobre `fuel.toNat`:
* `bytesAt s d off len = (List.range' off (len - off) 1).map (fun i => s.mem (d + UInt64.ofNat i))`;
  `bytesAt_drop` da `(bytesAt off len).drop k = bytesAt (off+k) len`, y `bytesAt_head4` expone los
  4 bytes de cabecera `b0..b3` en las direcciones `(d+off)+0..3`;
* `readU16_toNat_tlvType`/`readU16_eq_tlvType_mem` convierten `s.readU16 (d+off)` en
  `tlvType b0 b1` y `s.readU16 (d+off+2)` en `tlvLen b2 b3` (little-endian);
* `mintExtsOK_short` y `mintExtsOK_overshoot` cubren `len < off+4` y los saltos `l` más allá de
  `len`; `mintExtsOK_fuel_bound` formaliza que con combustible `k+1` se aceptan `k` entradas
  permitidas + terminador y con `k` no (el `fuel = 0` se comprueba antes que `len < off+4`);
* la inducción usa `toNat_sub_one` para `(fuel-1).toNat = n`, `toNat_off_add4_l` para
  `(off + 4 + l).toNat` y las cotas `len + 70000 < 2^64`, `off + 4 < 2^64` para que la aritmética
  UInt64 coincida con la de Nat.
No queda nada de este hueco (`TokenPolicy` y el bucle están conectados); la cobertura empírica
sigue siendo `token2022_tests`/`token2022_success_tests` para la CPI real a SPL Token/Token-2022.

### Contabilidad y aritmética de 64 bits

| Teorema | Qué garantiza |
|---|---|
| `fixed_point_step`, `fixed_point_frac_lt` | La suma en dos palabras del acumulador es exactamente `⌊r·S/total⌋` y la fracción queda canónica (`< S`) |
| `earned_split`, `earned_mono_amount`, `earned_mono_acc` | Lo ganado en un tramo está acotado por `amount·Δ/S + 1` (proporcional al stake, redondeo a favor del vault) y es monótono en `amount` y `acc` |
| `S_eq`, `S_lt_2pow64` | `S = 2^64−1`, representable en `u64` |
| `reach_accW_le`, `reach_accW_lt`, `reach_accF_lt`, `reach_acc_two_words` | `acc/S ≤ released`, `acc/S ≤ u64::MAX` si `budget ≤ u64::MAX`, fracción `< S`, y `acc < 2^64·S` (rango de las dos palabras del programa) |
| `accrue_step_div`, `accrue_frac_lt`, `accrue_accW_le` | Lo que un `accrue` suma a `accW` es exactamente `r/total`; la fracción añadida es `< S`; `harvest` conserva `accW ≤ released` |
| `reach_owed_le_rewardVault`, `reach_paid_le_budget`, `reach_owed_le_budget`, `reach_total_le_stakeVault`, `mark_le_acc` | `owed ≤ rewardVault`, `paid ≤ u64::MAX` si el presupuesto cabe, `owed ≤ u64::MAX`, `total ≤ stakeVault`, `mark ≤ acc` (los `checkedSub`/`checkedAdd` del programa no desbordan en estados alcanzables) |

## 4. Qué NO se demuestra (importante para el auditor)

1. **Refinamiento bytecode ↔ modelo.** `Model.lean` reproduce `Program.lean` a mano. El
   proyector de `lean-solana-kit` (v0.2.0) no cubre un programa de este tamaño: `lsk prove`
   daría `NOT PROVEN`; el intento con `Spec.Auto` agotó la memoria disponible (7,2 GB) en este
   equipo (`Proof/`). Por tanto, lo que hay sobre el binario es **evidencia empírica** en LiteSVM
   (fuzzing diferencial de 1 000 000 de pasos), no una demostración de que el `.so` refine al
   modelo. **Esto es el hueco formal principal.**
2. **Corrección del compilador `lean-svm` y del emisor sBPF.** Los teoremas no cubren el
   compilador ni Lean→sBPF; sólo el modelo matemático.
3. **Semántica de SPL Token / Token-2022 y de la CPI.** El modelo matemático no modela los
   programas de token. El fuzzing LiteSVM ahora sí comprueba saldos de token de cada usuario y
   de los vaults, y clasifica errores esperados (`Custom(1)` = SPL Token `InsufficientFunds`,
   `ArithmeticOverflow`, `Custom(9)` = `overWithdraw`), pero no demuestra nada sobre tokens con
   extensiones (transfer hooks, permanent delegate, freeze authority, etc.).
4. **Mints y riesgos externos.** Las extensiones Token-2022 que alteran transferencias o dan
   poderes de delegado/congelación se rechazan en `checkToken` (`badMint`, error 7): sólo se admiten
   los tipos 18–23 (metadatos/grupos); el filtro está **demostrado en Lean** sobre el parser puro
   (`TokenPolicy.mintExtsOK_rejects_dangerous`) y probado sobre el programa (tipos 1, 6, 10, 12, 14,
   15 y camino de éxito con tipo 18). Los vaults sólo aceptan immutable-owner; ver
   `THREAT_MODEL.md` §4–6. Sigue sin cubrirse formalmente la semántica de SPL Token ni que un mint
   SPL Token clásico tenga freeze authority o que su emisor congele cuentas (DoS, no robo); el
   modelo no modela autoridades del mint.
5. **Reloj y slots.** Se asume la semántica de `Clock.slot` de la SVM; no se modela
   manipulación de slots, saltos ni congestión. El modelo admite que el reloj retroceda.
6. **Cierre de cuentas / rent / lamports.** No hay instrucción de cierre; los tests cubren el
   flujo normal. No hay teorema sobre lamports ni sobre cuentas creadas por terceros con datos
   mal formados más allá de las comprobaciones de tamaño/owner/magic del programa.
7. **Autoridad de upgrade y despliegue.** El programa desplegado en devnet es actualizable por
   `2n6a2sv67QWaCteydvsAfQEHfPriYQepTCTg9XcdH9Tq`. La inmutabilidad total requiere desplegar
   con `--final` o `set-upgrade-authority --final` (no ejecutado: ver sección 8).
8. **Cobertura del fuzz.** El fuzz es muestreo determinista de un espacio enorme; 1 000 000 de
   pasos no es una prueba exhaustiva. Las direcciones de cuentas son aleatorias (no afectan a la
   semántica comprobada). El modelo diferencial no ve cuentas de token ajenas al flujo.

## 5. Evidencia empírica (salidas reales en `logs/` y `RESULTADOS.md`)

* **102 comprobaciones** deterministas en LiteSVM (Agave, SPL Token real):
  abrir/cerrar granja, depósito, retiro total/parcial, sobre-retiro (`Custom(9)`), dueño
  equivocado (`Custom(3)`), vault equivocado (`Custom(1)`), posición de otra granja (`Custom(2)`),
  firmas ausentes, instrucciones/datos inválidos, harvest idempotente, granja vacía, y
  **prueba de borde** con presupuesto `(2^32−1)²` y `total = 1` (acumulador en el tope de `u64`,
  `acc = (0, presupuesto)`, cobro exacto del presupuesto, vault a 0), y **filtro Token-2022**:
  `InitializeFarm` rechaza reward mint con TransferHook y `ClaimRewards` rechaza extensiones
  tipos 1, 6, 10, 12, 14 y 15 con `Custom(7)`, mientras el tipo 18 (metadata pointer) pasa el
  filtro (`token2022_tests`), y **camino de éxito real** con mints Token-2022 reales con extensión
  MetadataPointer (tipo 18): `InitializeFarm`, `Deposit` (1000), `ClaimRewards` (100 000) y `Withdraw`
  (1000) completan por la CPI real de Token-2022 (`token2022_success_tests`).
* **Fuzzing estructurado** (6 perfiles: `normal`, `largo`, `presupuesto~u64::MAX`,
  `rate_alto_1_slot`, `total_minimo_rate_max`, `total~u64::MAX`), con slots en fronteras
  (`start±1`, `stop±1`, `last`, saltos), cantidades en fronteras de `u64`, varias posiciones
  por dueño, y comparación tras **cada paso** de: registro de granja/posiciones == modelo,
  saldos de token del usuario y de los vaults, las cuatro invariantes de solvencia/presupuesto,
  y el resultado/errores esperados de la CPI (`Custom(1)`, `ArithmeticOverflow`, `Custom(9)`).
* **Carreras:** 100 000 pasos (semillas 1 y 2) y **1 000 000 pasos (semilla 7)**, todas con
  `0 fallos`. En la de 1M: 633 726 operaciones aceptadas, 206 053 rechazos esperados,
  1 000 000 de verificaciones de estado. Perfil `presupuesto~u64::MAX` pagó
  16 069 762 940 165 074 460 de 18 446 744 065 119 617 025; `total~u64::MAX` alcanzó
  `total = 9 223 372 036 854 775 806` (y 15 484 928 815 522 091 680 en la carrera de 100k,
  semilla 2); `accW` alcanzó `962 478 140 980 121 508` en `total_minimo_rate_max` (semilla 7) y
  `680 572 042 364 574 315` en semilla 1. En la de 100k (semilla 1): 62 829 aceptadas y
  21 056 rechazos; (semilla 2): 62 840 aceptadas y 21 072 rechazos.
* **Criterio de aceptación de release:** 0 discrepancias en ≥1 000 000 de pasos con los 6
  perfiles y semillas fijas (`STEPS=1000000 SEED=7`); cualquier discrepancia invalida el
  binario. Se ejecuta con `scripts/reproduce.sh --long` / `make reproduce-long`.
* **Integración real devnet:** cliente TypeScript (`clients/ts/`) ejecutó el flujo completo
  (InitializeFarm, Deposit, Harvest, ClaimRewards, Withdraw, EmergencyExit) contra el programa
  desplegado (`logs/ts-demo-devnet.log`): cobró 1 600 000 de un presupuesto de 3 000 000, el
  stake volvió íntegro y los vaults cumplieron sus invariantes (`logs/ts-show-devnet.log`).
  `verify <farm>` reconstruye las invariantes on-chain para todas las posiciones de la granja
  (`logs/ts-verify-devnet.log`: `OK: invariantes verificadas on-chain`).

## 6. Vectores de ataque económicos que la verificación formal NO cubre

El análisis vector por vector (¿aplica?, por qué, mitigación, evidencia) está en
`THREAT_MODEL.md`; resumen de los vectores económicos:

1. **Manipulación/anticipación de slots y front-running al `Harvest`.** `Harvest` es
   permissionless y de una cuenta. Un atacante puede adelantar el `Harvest` de otro pagando el
   cómputo; no hay pérdida de fondos, pero puede cambiar el reparto por redondeo entre
   posiciones (siempre a favor del vault). No hay commit-reveal ni incentive que lo impida.
2. **Congestión / spam de `Harvest` y de aperturas.** Cualquiera puede abrir granjas y
   llamar `Harvest`; el coste es rent + fees. No hay tasa ni límite por firmante; en congestión
   un usuario puede no conseguir liquidar a tiempo, pero su stake y su salida de emergencia
   siguen disponibles (sujeto a que la transacción se incluya).
3. **Orden de transacciones dentro de un slot (sandwich).** `Deposit`/`Withdraw` liquidan al
   `acc` del slot; los redondeos son a favor del vault. Un atacante que fuerce el orden puede
   sesgar fracciones mínimas, no el principal ni más de lo que el presupuesto ya liberó.
4. **Tokens con extensiones o autoridades.** Un mint de recompensa con freeze authority o
   transfer hook puede bloquear `ClaimRewards`/`InitializeFarm`; un stake token con
   extensiones raras puede fallar en la CPI. El programa sólo filtra ciertas extensiones
   Token-2022 (`badMint`).
5. **Token-2022 con transfer fee / interés** u otras extensiones permitidas pueden alterar las
   cantidades efectivamente transferidas y romper las invariantes contables; el diseño asume
   transferencias exactas (TransferChecked sin fee).
6. **Manipulación del reloj de la SVM.** No controlable por el usuario en Solana, pero la
   evidencia formal/modelo asume slots monótonos y sin saltos imposibles; el modelo admite
   retrocesos (se ignoran).
7. **Ataques de resource exhaustion en CPI / cuenta de posición.** `Deposit` con una posición
   nueva exige firmar la cuenta; una cuenta de posición de otra granja se rechaza
   (`Custom(2)`). No hay límite de posiciones por usuario (cada una cuesta su rent).
8. **Ataques económicos al presupuesto.** El presupuesto se deposita íntegro al abrir; no hay
   retirada de fondos no reclamados por el fundador ni admin. Lo no reclamado queda en el
   reward vault para siempre (no es de nadie). No hay riesgo de insolvencia por diseño, pero
   el capital bloqueado no se recupera.
9. **Upgrade authority.** Mientras exista, el operador puede cambiar el binario. Riesgo de
   "rug" por upgrade, no cubierto por los teoremas (ver sección 8).

## 7. Reproducibilidad (independiente del equipo)

* `SHA256SUMS`: `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185  build/yield_farm.so`.
* `scripts/reproduce.sh`: `rm -rf build && make`, comprueba `sha256sum -c SHA256SUMS`, verifica
  que no hay `sorry`, ejecuta `make proofs` y las pruebas LiteSVM y guarda logs en `logs/`.
  Con `--long` repite las carreras de 100k (semillas 1 y 2) y 1M (semilla 7).
* `Dockerfile`: Debian bookworm + Lean 4.36.0 (elan) + rustc/cargo 1.100.1 (rustup) +
  dependencias fijadas por `lake-manifest.json` y `tests/Cargo.lock`; ejecuta
  `scripts/reproduce.sh` dentro del contenedor. Uso:
  `docker build -t yield-farm-repro .` y `docker run --rm yield-farm-repro sha256sum build/yield_farm.so`.
  Verificado en esta máquina con buildx y `Dockerfile` **multi-stage**: `logs/docker-buildx-102.log`
  registra `docker buildx build --load --progress=plain -t yield-farm-repro .` (exit 0) y
  `docker run --rm yield-farm-repro sha256sum build/yield_farm.so` =
  `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`; el `RUN ./scripts/reproduce.sh`
  del contenedor termina con salida 0 y `102 ok, 0 fallos`. La etapa final sólo lleva el `.so`,
  `logs/`, `SHA256SUMS` y documentación (imagen 127 MB). `logs/docker-buildx-102-cache.log` es el
  mismo build con la capa de dependencias (`lake build Kit` + `lean-svm`) separada y
  `--mount=type=cache` en `.lake`, `tests/target` y registros de cargo: 1423 s la capa de
  dependencias + 1012 s `reproduce.sh` (~41 min la primera vez); una segunda ejecución tras
  cambiar documentación/fuentes reutilizó la capa de dependencias y los cachés
  (`logs/docker-buildx-102-cache2.log`: `#15 DONE 42.8s`, exit 0, `102 ok, 0 fallos`, mismo hash).
  Logs previos
  (`logs/docker-buildx.log`, `logs/docker-container-*.log`) corresponden al binario anterior de
  20 656 bytes.
* Logs versionados: `logs/toolchain.log`, `logs/build.log`, `logs/sha256.log`,
  `logs/proofs.log`, `logs/tests.log`, `logs/fuzz-100000-seed1.log`,
  `logs/fuzz-100000-seed2.log`, `logs/fuzz-1000000-seed7.log`,
  `logs/ts-demo-devnet.log`, `logs/ts-show-devnet.log`.

## 8. Despliegue e inmutabilidad

Programa devnet actual: actualizable por `2n6a2sv67QWaCteydvsAfQEHfPriYQepTCTg9XcdH9Tq`
(keypair en `keys/yield_farm-keypair.json`, ignorado por git; **es la autoridad de upgrade**).
Tras la auditoría externa, para alinearse con la "reference farm" (sin posibilidad de cambiar
el binario), el comando es:

```sh
solana program deploy build/yield_farm.so \
  --program-id keys/yield_farm-keypair.json --final --url mainnet-beta
# o, sobre un programa existente:
solana program set-upgrade-authority GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi --final --url <cluster>
```

`scripts/finalize.sh` automatiza el paso con red de seguridad: por defecto hace dry-run
(comprueba `SHA256SUMS`, consulta el programa, descarga el binario desplegado y exige que su
SHA-256 sea igual al local, y comprueba que el firmante es la authority); con `--execute` ejecuta
`set-upgrade-authority --final` (o `deploy --final` si no existe), verifica después que la
authority es nula y guarda `logs/finalize.log` con Program ID y hash en cadena.

**No se ha ejecutado** en esta ronda: se recomienda esperar a cerrar la auditoría (el dry-run sí
se ejecutó y está en `logs/finalize-dryrun.log`). Una vez sin authority, el programa no puede
actualizarse ni siquiera por su creador.

## 9. Paquete de evidencia entregado

```
YieldFarm/Program.lean      programa on-chain
YieldFarm/Model.lean        modelo en Nat
YieldFarm/Theorems.lean     teoremas de corrección
YieldFarm/Overflow.lean     cotas de 64 bits
YieldFarm/TokenPolicy.lean   parser puro TLV Token-2022 + teoremas
YieldFarm/AccrueRefines.lean refinamiento parcial de accrue (ramas tempranas)
YieldFarm/TokenPolicyRefines.lean lemas de lectura readU16 ↔ tlvType
tests/src/main.rs           LiteSVM: 102 checks + fuzzing estructurado (6 perfiles, CPI/saldos)
scripts/reproduce.sh        reconstrucción + hash + proofs + tests
scripts/axioms.lean         #print axioms
Dockerfile, .dockerignore   entorno fijado
SHA256SUMS                  hash esperado
logs/                       salidas reales (build, proofs, tests, fuzz 100k/1M, demo TS devnet)
clients/ts/                 cliente TypeScript + guía de usuario
AUDIT.md                    este documento
THREAT_MODEL.md             threat model: 18 vectores, aplicabilidad, mitigación y evidencia
scripts/finalize.sh         --final con verificación (dry-run por defecto)
```

## 10. Comandos de re-verificación (para el auditor)

Todo el paquete es autocontenido; desde la raíz del repo:

```sh
# 1) Reconstrucción limpia + hash + verificación formal + pruebas LiteSVM (escribe logs/)
./scripts/reproduce.sh

# 2) Pruebas LiteSVM sueltas (fuzz de 3000 pasos por defecto; STEPS/SEED/MODE)
make test
RUSTC_WRAPPER= STEPS=1000000 SEED=7 cargo run --release --manifest-path tests/Cargo.toml

# 3) Teoremas y axiomas (kernel de Lean; lista completa en scripts/axioms.lean)
make proofs
lake env lean scripts/axioms.lean

# 4) Contenedor fijado (multi-stage); hash del .so construido dentro
docker buildx build --load --progress=plain -t yield-farm-repro .
docker run --rm yield-farm-repro sha256sum build/yield_farm.so
#    esperado: 00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185

# 5) Invariantes on-chain con el cliente TS (todas las posiciones de la granja)
cd clients/ts && npm install && npm run build
node dist/index.js verify <FARM_PUBKEY>

# 6) Estado del programa y binario desplegado; comprobación de inmutabilidad (dry-run)
solana program show --output json GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi --url devnet
solana program dump GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi /tmp/deployed.so --url devnet
sha256sum /tmp/deployed.so
./scripts/finalize.sh --dry-run
```

Teoremas a re-probar y qué se espera de `#print axioms` (sólo `propext`, `Quot.sound`,
`Classical.choice` según el caso; ninguno adicional):

- `YieldFarm.Proofs.reach_inv`, `reach_rewards_bounded`, `reach_solvent_rewards`,
  `reach_solvent_stake`, `withdraw_succeeds`, `withdraw_settles`, `claim_twice_second_zero`,
  `exit_always_succeeds`, `exit_pays_stake`, `params_immutable`, `fixed_point_step`, `earned_split`.
- `YieldFarm.Overflow.reach_accW_le`, `reach_accW_lt`, `reach_accF_lt`, `reach_acc_two_words`,
  `mark_le_acc`, `reach_owed_le_budget`, `reach_total_le_stakeVault`, etc.
- `YieldFarm.TokenPolicy.mintExtsOK_rejects_dangerous` (sin axiomas),
  `mintExtsOK_accepts_safe`, `mintExtsOK_short`, `mintExtsOK_overshoot` (`propext`, `Quot.sound`).
- `YieldFarm.TokenPolicyRefines.readU16_toNat_tlvType`, `readU16_eq_tlvType_mem`
  (`propext`, `Quot.sound`).
- `YieldFarm.Refines.accrue_early_le_last`, `accrue_empty_total` (`propext`, `Classical.choice`,
  `Quot.sound`).

Resultado esperado de los comandos: `sha256sum -c SHA256SUMS` → `La suma coincide`; `make test` →
`102 ok, 0 fallos`; fuzz 1M → `0 fallos en 1000000 pasos`; `verify` → `OK: invariantes verificadas
on-chain`; `finalize.sh --dry-run` → `OK: hash desplegado == hash local` y `OK: firmante == authority`.

## 11. Trabajo propuesto para el auditor

1. Revisión independiente de `Program.lean` frente a `Model.lean`/`Theorems.lean` (o prueba de
   refinamiento con más memoria/tiempo).
2. Auditoría del binario `.so` y del compilador `lean-svm` (o de su cadena de confianza).
3. Revisión de la CPI a SPL Token/Token-2022 y de extensiones permitidas (error 7).
4. Revisión de los vectores económicos de la sección 6 (slots, congestión, front-running).
5. Verificación del hash y reproducción con `Dockerfile`/`scripts/reproduce.sh` y rerun del
   fuzz de 1M.
6. Recomendación sobre el momento de ejecutar `--final` y sobre el despliegue en mainnet.


## 12. Gaps formales conocidos (resumen para el auditor)

| # | Gap | Qué falta exactamente | Evidencia / mitigación actual |
|---|---|---|---|
| a | Refinamiento bytecode ↔ modelo/fuente | `Refines Built.yield_farm YieldFarm.entrypoint` no está demostrado; el proyector `lsk prove` no cubre este tamaño (`Proof/` tiene la definición del build y el intento, sin cierre) | Pruebas LiteSVM (102 checks) y fuzz diferencial de 1 000 000 de pasos con CPI/saldos; el hueco formal principal |
| b | Correspondencia `SolanaM` ↔ `TokenPolicy` | **CERRADO** (2026-12-16): `mintExts_reads_exactly_tlv` y `mintExts_166_reads_exactly_tlv` demuestran que `Program.mintExts` acepta sii `mintExtsOK fuel.toNat (bytesAt s d off.toNat len.toNat)`, sin cambiar el estado, bajo `len + 70000 < 2^64` y `off + 4 < 2^64` (siempre ciertas para cuentas Solana reales); lemas auxiliares: `readU16_toNat_tlvType`, `bytesAt_drop`, `bytesAt_head4`, `mintExtsOK_short`, `mintExtsOK_overshoot`, `mintExtsOK_fuel_bound` | `YieldFarm/TokenPolicyRefines.lean` (completo, sin `sorry`); `token2022_tests` y `token2022_success_tests` para la CPI real |
| c | Refinamiento parcial de `accrue` | **Rama general de `accrue`: no refinada.** `lsk prove` no cubre `checkedMul64`/`mulDiv64`/bucles; dos ramas triviales demostradas (`t ≤ last` y `total = 0`). Falta la rama general (`checkedMul64` + `mulDiv64` + `checkedAdd64` + acarreo de dos palabras) y relacionar la tripleta con `Model.accrue`. **Mitigación**: la rama general se cubre con fuzz de 1M de pasos y con la prueba diferencial contra `Model.accrue` (más `fixed_point_step` para la aritmética) | `AccrueRefines.lean` (`accrue_early_le_last`, `accrue_empty_total`); `fixed_point_step` en `Theorems.lean`; `logs/fuzz-1000000-seed7.log` |
| d | Semántica completa de SPL Token/Token-2022 | Sólo se filtra el TLV del mint y se prueban transferencias reales por CPI en LiteSVM; no hay modelo formal de SPL Token/Token-2022, de sus autoridades (freeze, permanent delegate, etc.), ni de las extensiones de cuenta (`MemoTransfer`/`CpiGuard` en cuentas de usuario) | `THREAT_MODEL.md` §4–7; pruebas reales de rechazo/éxito en LiteSVM |
| e | Riesgos económicos del THREAT_MODEL | Los 18 vectores están analizados cualitativamente; no hay modelo económico formal (slots, congestión, front-running/sandwich, incentivos de `Harvest`) | `THREAT_MODEL.md`; teoremas de corrección contable (`earned_split`, redondeo a favor del vault, `reach_rewards_bounded`) que acotan el impacto |
| f | Lista blanca Token-2022 y usabilidad | Whitelist 18–23 rechaza 2 261 de 2 532 mints Token-2022 verificados de Jupiter (89,3 %); el censo extendido de configuraciones muestra que sólo 4 rechazados (0,18 %) tienen todas sus extensiones peligrosas inertes hoy (1 inmutable), así que ampliar a "configuración inerte" sólo añadiría 4 mints (275 = 10,9 %) | **Decisión de producto 2026-12-16: mantener opción (a), whitelist estricta 18–23** (granja para SPL Token clásico o Token-2022 con metadatos/grupos); datos y tabla por extensión en `THREAT_MODEL.md` §4, `logs/token2022-mainnet-census-summary.txt` |

## 13. Alcance propuesto de auditoría

Punto de partida para el auditor externo (lo que se pide revisar y lo que no se demuestra):

**(a) Binario y reproducibilidad.** `build/yield_farm.so` de 20 672 bytes con SHA-256
`00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`; reconstruible con
`Dockerfile`/`scripts/reproduce.sh` (`logs/docker-buildx-102-cache2.log`: `#15 DONE 42.8s` con
caché, `102 ok, 0 fallos`). Program ID devnet `GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi`;
`scripts/finalize.sh --dry-run` verifica hash desplegado == local y firmante == authority.

**(b) Teoremas a re-probar con `#print axioms` (lista completa en `scripts/axioms.lean`).**
- Contabilidad de recompensas: `reach_inv`, `reach_rewards_bounded`, `reach_solvent_rewards`,
  `reach_solvent_stake`, `withdraw_succeeds`, `withdraw_settles`, `claim_twice_second_zero`,
  `exit_always_succeeds`, `exit_pays_stake`, `params_immutable`, `fixed_point_step`, `earned_split`.
- Aritmética de 64 bits: `reach_accW_le`, `reach_accW_lt`, `reach_accF_lt`, `reach_acc_two_words`,
  `mark_le_acc`, `reach_owed_le_budget`, `reach_total_le_stakeVault`, etc. (`Overflow.lean`).
- Token-2022: `mintExtsOK_rejects_dangerous` (sin axiomas), `mintExtsOK_accepts_safe`,
  `mintExtsOK_short`, `mintExtsOK_overshoot`, `mintExtsOK_fuel_bound`, `mintExts_fuel_bound`,
  `readU16_toNat_tlvType`, `readU16_eq_tlvType_mem`, `readU16_eq_tlvType_mem_add`,
  `mintExts_reads_exactly_tlv`, `mintExts_166_reads_exactly_tlv`.
- `accrue`: `accrue_early_le_last`, `accrue_empty_total` (ramas tempranas).
Axiomas permitidos: sólo `propext`, `Quot.sound`, `Classical.choice` según el caso; ninguno
adicional (sin `sorryAx`).

**(c) Gaps formales conocidos (esperados, no son fallos de la auditoría).**
- `Refines Built.yield_farm YieldFarm.entrypoint` (bytecode ↔ modelo/fuente) no demostrado;
  `lsk prove` no cubre el tamaño; cubierto por 102 checks LiteSVM + fuzz diferencial 1M.
- ~~`SolanaM` ↔ `TokenPolicy`~~: **cerrado** el 2026-12-16 (`mintExts_reads_exactly_tlv`; ver §12.b).
- Rama general de `accrue`: no refinada (`lsk prove` no cubre `checkedMul64`/`mulDiv64`/bucles);
  dos ramas triviales demostradas; cubierta por fuzz 1M y prueba diferencial.
- Semántica completa de SPL Token/Token-2022 y modelo económico formal (THREAT_MODEL §4–7).

**(d) Vectores económicos del THREAT_MODEL.** Los 18 vectores de `THREAT_MODEL.md` (slots,
congestión, front-running, redondeo, salida garantizada, administración, upgrade authority,
capital no reclamado, depósitos tardíos/flash loans, etc.); no hay modelo económico formal; los
teoremas contables acotan el impacto de redondeo, solvencia y tope de recompensas.

**(e) Decisión de whitelist Token-2022.** **Opción (a): whitelist estricta 18–23** (SPL Token
clásico o Token-2022 con sólo metadatos/grupos). Censo reproducido (`logs/token2022-mainnet-census.json`):
271/2 532 mints verificados aceptados (10,7 %); los 2 261 rechazados son 89,3 %, y sólo 4 (0,18 %)
tienen configuración inerte hoy (1 inmutable), por lo que no se adopta la opción (b); la opción (c)
(aceptar todo) se descarta por riesgo de transfer hook/permanent delegate/paused. Esta decisión
fija el alcance: el filtro Token-2022 se audita como está; no hay que auditar extensiones 25/26
porque se rechazan.

**Fuera de alcance:** auditoría del compilador `lean-svm`/Lean 4.36.0 (cadena de confianza),
riesgos de la blockchain Solana, y la ejecución de `finalize.sh --execute` (condicionada a que el
auditor dé el visto bueno).
