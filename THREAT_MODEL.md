# Threat model — YieldFarm

Documento complementario de `AUDIT.md`. Para cada vector: si aplica a esta granja, por qué
(aplica o no) y qué mitigación existe (teorema, diseño, prueba o “aceptado como riesgo”).
Fecha: 2026-12-15. Binario auditado: `build/yield_farm.so` (20 672 bytes, SHA-256
`00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`).

## Resumen

| # | Vector | ¿Aplica? | Mitigación / evidencia | Estado |
|---|---|---|---|---|
| 1 | Manipulación/retroceso de slots | Parcial | Semántica `Clock.slot` de la SVM; `reach_inv` cubre cualquier slot (incluso retroceso); `start ≤ last ≤ stop`; `accrue` monótono e idempotente | Aceptado (supuesto de plataforma) |
| 2 | Congestión / spam de `Harvest` y aperturas | Sí | `withdraw_succeeds`, `exit_always_succeeds`, `reach_solvent_*`; sin pérdida de fondos; sólo disponibilidad temporal | Aceptado (riesgo de red) |
| 3 | Front-running / sandwich de `Harvest`, `Deposit`, `Withdraw`, `Claim` | Sí, impacto acotado | `earned_split` (redondeo a favor del vault), `claim_twice_second_zero`, `withdraw_settles`; el presupuesto es fijo, no hay precio ni oracle | Aceptado (sin ganancia de principal) |
| 4 | Token-2022 con extensiones peligrosas (transfer hook, transfer fee, permanent delegate, interest bearing, default account state) | No (rechazado) | `checkToken`/`mintExts` sólo admiten extensiones 18–23 (metadatos/grupos); el resto da `Custom(7)` (`badMint`). Filtro demostrado en Lean (`TokenPolicy.mintExtsOK_rejects_dangerous`), pruebas LiteSVM para tipos 1, 6, 10, 12, 14, 15 y apertura, y camino de éxito real con Token-2022 MetadataPointer | Mitigado (con demostración del parser puro) |
| 5 | Mint con freeze authority o cierre/transferencia bloqueada | Sí (DoS, no robo) | No hay teorema sobre autoridades del mint; un freeze de la cuenta del usuario/vault impide `Claim`/`Withdraw`/`Exit` (CPI falla). El stake no se pierde contablemente; el reward vault queda bloqueado | Aceptado como riesgo del token (documentado) |
| 6 | Token-2022 con transfer fee / interest bearing u otras extensiones que alteren cantidades | No (rechazado) | `checkToken` (`badMint`, Custom(7)); además los vaults sólo admiten 165 bytes o 170 con immutable-owner (`checkVault`, `badVault` Custom(5)) | Mitigado |
| 7 | Reentrancy / callback desde CPI | No | SPL Token clásico no tiene callbacks; Token-2022 transfer hooks (tipo 14) están rechazados; las instrucciones no hacen CPI a programas arbitrarios (token program se valida con `tokenKind`: SPL Token o Token-2022) | Mitigado por diseño |
| 8 | Spam de cuentas posición / agotamiento de rent o cómputo | Sí (coste para el atacante) | Cada posición paga su rent; no hay límite por usuario; las cuentas de granja/posición deben firmar al crearse; `Deposit` sólo toca las cuentas pasadas | Aceptado (sin impacto en otros usuarios) |
| 9 | Cuentas de token delegadas / close authority / nativa | No en vaults | `checkVault` exige dueño = autoridad PDA, sin delegado (`readDataU32 72 == 0`), state inicializado (`108 == 1`), sin is-native/delegado (`109 == 0`), sin close authority (`129 == 0`); error `Custom(5)` | Mitigado |
| 10 | Confusión de cuentas: granja equivocada, posición de otra granja/dueño, vault equivocado | No | `wrongVault` (1), `wrongFarm` (2), `wrongOwner` (3); pruebas deterministas; `reach_inv` sobre el modelo | Mitigado |
| 11 | Extracción por redondeo / truncación | No a favor del usuario | `fixed_point_step`, `fixed_point_frac_lt`, `earned_split`, `earned_mono_amount`, `earned_mono_acc`: todos los redondeos favorecen al vault | Mitigado |
| 12 | Reclamar más que el presupuesto / doble claim | No | `reach_rewards_bounded`, `reach_solvent_rewards`, `claim_twice_second_zero` | Mitigado |
| 13 | Bloqueo de principal (exit) por bug de recompensas | No | `exit_always_succeeds`, `exit_pays_stake`: salida siempre disponible, devuelve el stake exacto sin tocar `acc/last/paid/rewards` | Mitigado |
| 14 | Cambio de parámetros / pausa / comisión / admin | No | No hay instrucción de administración; `params_immutable`; sin owner, sin pausa, sin comisión | Mitigado |
| 15 | Capital bloqueado no reclamado | Sí (por diseño) | El presupuesto completo se transfiere al abrir; no hay retiro de lo no reclamado; queda en el reward vault a disposición de nadie | Aceptado (diseño) |
| 16 | Flash loan / depósito tardío para capturar recompensas pasadas | No | `inv_deposit`/`openPosition`: al depositar `mark := acc` actual; lo ganado antes no es reclamable; `earned_mono_acc` | Mitigado |
| 17 | Upgrade authority (cambio de binario por el operador) | Sí, hasta `--final` | Documentado en `AUDIT.md` §8; `scripts/finalize.sh` verifica hash del desplegado y ejecuta `--final`. Mientras exista authority, es un riesgo de confianza operativa | Pendiente (despliegue mainnet con waiver Lean Client; authority nula tras `--final`) |
| 18 | Análisis estático/refinamiento del binario | — | El modelo `Model.lean` no está demostrado equivalente al `.so` (hueco formal); evidencia empírica: 102 comprobaciones y fuzz de 1M con CPI/saldos | Limitación conocida |

## Detalle por vector

### 1. Reloj y slots
La SVM expone `Clock.slot`; el programa no puede leer timestamps ni otras fuentes. El modelo
(`Reach`) cuantifica sobre **cualquier** slot, incluso si el reloj retrocede: `accrue` ignora
`now ≤ last` (`accrue_of_le`), y `start ≤ last ≤ stop` se conserva (`inv_accrue`). No hay
teorema sobre la política de inclusión de transacciones de los validadores; un slot futuro puede
llegar antes o después. Mitigación: ninguna adicional; es un supuesto estándar de Solana.
Evidencia: `YieldFarm/Theorems.lean` (`reach_inv`, `accrue_idem`, `accrue_acc_ge`).

### 2. Congestión / spam
`Harvest` es permisionless y de una sola cuenta; cualquiera puede llamarlo repetidamente. No
mueve fondos ni cambia el derecho de nadie: sólo lleva `last` y `acc` hasta el slot actual
(`harvest_fields`). Un usuario puede no conseguir liquidar en el momento deseado, pero
`Withdraw` (siempre que `amount ≤ stake`) y `EmergencyExit` siempre tienen éxito en el modelo
(`withdraw_succeeds`, `exit_always_succeeds`), y las recompensas ya ganadas no se pierden por
esperar (`inv_accrue`). El único coste es la fee de la transacción.
Queda aceptado como riesgo de disponibilidad de la red.

### 3. Front-running / sandwich
* **Harvest**: adelantarlo no otorga fondos al atacante (no recibe pago; sólo el llamador paga
  la fee). Cambia el instante en que `acc` se materializa, pero `acc != reclamado` y el reparto
  por redondeo es a favor del vault (`earned_split`, `fixed_point_step`).
* **Deposit/Withdraw**: el valor por unidad se fija con `acc` del slot; un depósito no puede
  reclamar lo anterior (`mark := acc`), un retiro liquida antes de reducir `stake`
  (`withdraw_settles`). Redondeos favorecen al vault.
* **Claim**: pagar `due` dos veces en el mismo slot está demostrado imposible
  (`claim_twice_second_zero`); el orden de transacciones no crea dinero.
No hay oracle, precio, AMM ni préstamo que manipular. Impacto máximo: fracciones de unidad base
por redondeo, siempre a favor del vault. Aceptado.

### 4. Token-2022: extensiones peligrosas
`checkToken` se ejecuta en **toda** instrucción que recibe un mint (apertura para `reward_mint`;
depósito/retiro/salida/claim para el `mint` del vault correspondiente). `mintExts` recorre el
TLV del mint desde el offset 166 y exige `18 ≤ tipo ≤ 23` (MetadataPointer, TokenMetadata,
GroupPointer, TokenGroup, GroupMemberPointer, GroupMemberToken); cualquier otra extensión —
`TransferFeeConfig(1)`, `DefaultAccountState(6)`, `InterestBearingConfig(10)`,
`PermanentDelegate(12)`, `TransferHook(14)`, `TransferHookAccount(15)`, etc.— falla con
`E.badMint = Custom(7)`. Si el mint no tiene extensiones (longitud 82/165/166) el filtro pasa.
Los vaults además rechazan cualquier extensión de cuenta salvo immutable-owner (tipo 7,
170 bytes) en `checkVault` (`Custom(5)`).

**Lista blanca y decisión de diseño.** La lista blanca es deliberadamente mínima: sólo los tipos
18–23 (MetadataPointer, TokenMetadata, GroupPointer, TokenGroup, GroupMemberPointer,
GroupMemberToken), porque son los únicos que no cambian el importe ni la mecánica de una
transferencia. Se rechaza todo lo demás, aunque alguna extensión sea benigna o útil:
* En un **mint** Token-2022 válido, ImmutableOwner(7), MemoTransfer(8) y CpiGuard(11) no son
  extensiones de mint válidas (son de cuenta); si aparecieran en los bytes del mint, el parser
  conservador las rechaza igualmente. Otras extensiones de mint fuera de 18–23: MintCloseAuthority(3)
  (puede cerrar el mint), NonTransferable(9) (impide depositar/retirar), InterestBearingConfig(10)
  (sólo afecta a la UI, pero se rechaza por conservadurismo), ConfidentialTransferFee(16/17), etc.
* En las **cuentas de usuario** el programa sólo exige `len ≥ 165` y dueño = firmante; una cuenta
  con ImmutableOwner(7) funciona; una con MemoTransfer(8) puede fallar al recibir transferencias
  del programa (la CPI no adjunta memo) y una con CpiGuard(11) puede fallar al depositar (bloquea
  transferencias por CPI desde esa cuenta). Son decisiones del usuario sobre su cuenta, no del
  protocolo; se documentan para que un mint/cuenta con extensiones "benignas" no sorprenda.
Si en el futuro se quiere ampliar la lista blanca (p. ej. aceptar 9 o 10), hay que cambiar
`TokenPolicy.allowedExt`/`mintExtsOK` y el `require` de `Program.mintExts` y volver a demostrar
`mintExtsOK_rejects_dangerous` con la nueva lista.

**Impacto cuantificado de la lista blanca (medición propia, 2026-12-15).** El censo reproducible
`scripts/token2022_census.cjs` (salida en `logs/token2022-mainnet-census.json`) toma la lista de
tokens verificados de Jupiter (`lite-api.jup.ag/tokens/v2/tag?query=verified`: 3 852 tokens, de
ellos 2 532 son mints Token-2022) y consulta cada mint en mainnet-beta con `getMultipleAccounts`,
parseando el TLV desde el offset 166. Resultado:

| Población (mints Token-2022 verificados) | Mints | % |
|---|---|---|
| Sin extensiones de mint | 4 | 0,2 % |
| Sólo extensiones 18–23 (las acepta la granja) | 267 | 10,5 % |
| Con alguna extensión fuera de 18–23 (la granja la rechaza con `badMint`) | 2 261 | 89,3 % |

Tipos de extensión encontrados (un mint puede tener varios): 18 MetadataPointer (2 512),
19 TokenMetadata (2 512), 14 TransferHook (2 187), 4 ConfidentialTransferMint (2 171),
26 Pausable (2 171), 6 DefaultAccountState (2 169), 25 ScaledUiAmount (2 161),
12 PermanentDelegate (1 691), 1 TransferFeeConfig (91), 16 ConfidentialTransferFeeConfig (24),
3 MintCloseAuthority (22), 28 (7), 10 InterestBearingConfig (2). Muchos de los TransferHook
observados tienen el `program_id` vacío (slot reservado, inerte hoy), pero la extensión está
presente y su authority puede apuntarlo a un programa después; la granja no distingue ese caso.

**Censo extendido de configuraciones (medición propia, 2026-12-16).** El mismo script
(`scripts/token2022_census.cjs`, salida actualizada en `logs/token2022-mainnet-census.json` y
resumen en `logs/token2022-mainnet-census-summary.txt`) parsea ahora el valor de cada extensión con
los layouts de `spl-token-2022` 6.0.0/8.0.1 (las longitudes observadas coinciden exactamente:
TransferFeeConfig 108, ConfidentialTransferMint 65, DefaultAccountState 1, InterestBearingConfig 52,
PermanentDelegate 32, TransferHook 64, ConfidentialTransferFeeConfig 129, ScaledUiAmount 56,
Pausable 33, MintCloseAuthority 32, ConfidentialMintBurn 32) y clasifica cada mint rechazado:

* `inertNow`: ninguna de sus extensiones peligrosas altera hoy las transferencias normales
  (hook con `program_id` cero, delegate cero, paused=false, default state=initialized, fee bps=0,
  scaled multiplier=1, confidential mint sin authority/auto-approve/auditor, etc.).
* `immutableInert`: además no hay autoridad en la extensión que pueda activarla después.
* `active`: al menos una extensión tiene configuración activa hoy.

| Extensión | Mints | Inerte hoy | Inerte inmutable | Activa hoy | Inerte pero mutable después |
|---|---:|---:|---:|---:|---:|
| 14 TransferHook | 2 187 | 2 177 | 0 | 10 | 2 177 |
| 12 PermanentDelegate | 1 691 | 0 | 0 | 1 691 | 0 |
| 4 ConfidentialTransferMint | 2 171 | 0 | 0 | 2 171 | 0 |
| 26 Pausable | 2 171 | 2 171 | 0 | 0 | 2 171 |
| 6 DefaultAccountState | 2 169 | 2 166 | 2 166 | 3 | 0 |
| 25 ScaledUiAmount | 2 161 | 1 158 | 0 | 1 003 | 1 158 |
| 1 TransferFeeConfig | 91 | 13 | 1 | 78 | 12 |
| 16 ConfidentialTransferFee | 24 | 0 | 0 | 24 | 0 |
| 3 MintCloseAuthority | 22 | 0 | 0 | 22 | 0 |
| 28 ConfidentialMintBurn | 7 | 0 | 0 | 7 | 0 |
| 10 InterestBearingConfig | 2 | 0 | 0 | 2 | 0 |

Resultado a nivel de mint rechazado (2 261):
**sólo 4 mints (0,18 %) tienen todas sus extensiones peligrosas inertes hoy**, y sólo **1** (0,04 %)
es inerte e inmutable; **2 257 (99,82 %) tienen al menos una extensión con configuración activa**
(en particular, los 2 171 ConfidentialTransferMint tienen `authority` no nula y los 1 691
PermanentDelegate tienen delegate no nulo; los 2 177 hooks inertes tienen autoridad no nula que
puede apuntarlos a un programa). Por tanto una política "aceptar tipos peligrosos si su
configuración es inerte" sólo ampliaría la granja de 271 a **275 mints (10,9 % de los 2 532)**, y
la variante inmutable a 272. El coste de implementar y demostrar esa política (parsear cada
configuración, añadir campos al modelo, teorema nuevo y tests) no se justifica por 4 mints.

**Decisión de producto (2026-12-16): mantener la opción (a), lista blanca estricta 18–23.** La
granja queda declarada para tokens "limpios": SPL Token clásico o Token-2022 con extensiones
sólo de metadatos/grupos (18–23). No se adopta la opción (b) (configuración inerte) por el
resultado anterior (0,18 % adicional, y las configuraciones inertes son en su mayoría mutables
después); tampoco la opción (c) (aceptar todo y delegar en el usuario), porque un transfer hook,
permanent delegate o paused activo cambia la mecánica de transferencia y rompería las garantías de
la granja. Se documenta para que los usuarios sepan que la granja hoy es efectivamente "Token-2022
con extensiones de metadatos/grupos solamente" o SPL Token clásico. Límite del censo: es una
muestra de la lista verificada de Jupiter (3 852 tokens), no un censo de toda la cadena
(`getProgramAccounts` sobre Token-2022 está rechazado por los RPC públicos); los layouts de
configuración son los de `spl-token-2022` 6.0.0/8.0.1, versiones contemporáneas de las extensiones
25/26.

**Plan si en el futuro se decide ampliar la lista blanca (decisión reversible).** La decisión (a)
no es una puerta cerrada; ampliarla a "configuración inerte" requeriría, en este orden:
1. extender `TokenPolicy.allowedExt` (y la condición `18 ≤ t ≤ 23` de `mintExts`/`mintExtsOK`)
   con los tipos adicionales y sus reglas de configuración;
2. añadir un predicado puro `isInertConfig : tipo → List UInt8 → Bool` que lea la configuración
   de cada extensión (p. ej. TransferHook `program_id = 0` en los bytes 32..64, PermanentDelegate
   delegate = 0, Pausable `paused = 0`), separando "inerte hoy" de "inmutable" (autoridad nula);
3. demostrar `mintExtsOK_with_inert_config_accepts` (si el TLV alcanza sólo tipos admitidos o
   peligrosos con configuración inerte, el parser acepta) y re-probar
   `mintExtsOK_rejects_dangerous` con la nueva política, actualizando los teoremas de
   refinamiento `mintExts_reads_exactly_tlv`/`mintExts_166_reads_exactly_tlv` si cambia el parser;
4. añadir tests positivos con mints reales inertes (LiteSVM/Token-2022) y negativos con la misma
   extensión activa, además de los actuales;
5. actualizar y re-ejecutar el censo (`scripts/token2022_census.cjs`) para medir el nuevo
   porcentaje de aceptación; hoy sólo sumaría 4 mints (275/2 532 = 10,9 %), por lo que no se hizo.
La opción (c) (aceptar todo) no es una extensión de este plan: exigiría retirar `badMint` y
rehacer el modelo de seguridad de transferencias.

**Demostración formal del filtro.** `YieldFarm/TokenPolicy.lean` define el parser puro
`mintExtsOK : Nat → List UInt8 → Bool` sobre los bytes del TLV y demuestra:
* `mintExtsOK_rejects_dangerous`: si el recorrido alcanza una entrada con tipo fuera de 18..23
  (`ReachesDangerous tlv`), `mintExtsOK fuel tlv = false` (sin axiomas);
* `mintExtsOK_accepts_safe`: si todas las entradas alcanzadas son 18..23 y termina/queda <4 bytes
  (`SafeTLV fuel tlv`), devuelve `true` (`propext`);
* ejemplos por `decide`: tipos 1, 6, 10, 12, 14, 15 → `false`; 18..23 → `true`; tipo 14 tras una
  entrada 18 → `false`.
`Program.mintExts` aplica el mismo predicado puro `allowedExt` en cada entrada. **El bucle que lee
la memoria desde la mónada `SolanaM` está refinado formalmente al parser de listas**
(`YieldFarm/TokenPolicyRefines.lean`): `mintExts_reads_exactly_tlv` (y su instancia de `checkToken`
`mintExts_166_reads_exactly_tlv`) demuestran que `Program.mintExts` acepta sii `mintExtsOK` acepta
el corte de memoria `bytesAt s d off len`, sin cambiar el estado, bajo `len + 70000 < 2^64` y
`off + 4 < 2^64` (cotas siempre holgadas para cuentas Solana reales). También están demostrados
`readU16_toNat_tlvType`, `mintExtsOK_short`/`mintExtsOK_overshoot` y `mintExtsOK_fuel_bound`.
La CPI real a SPL Token/Token-2022 sigue cubierta por `token2022_tests`/`token2022_success_tests`.

Cobertura: `token2022_tests` en `tests/src/main.rs` (tipos 1, 6, 10, 12, 14, 15 → `Custom(7)`;
tipo 18 pasa el filtro; `InitializeFarm` con reward mint tipo 14 → `Custom(7)`) y
`token2022_success_tests` (mints Token-2022 reales con MetadataPointer tipo 18 inicializada:
`InitializeFarm`, `Deposit` 1000, `ClaimRewards` 100 000 y `Withdraw` 1000 completan por la CPI
real de Token-2022 de LiteSVM).
Nota para el auditor: el mint de **stake** no se pasa en `InitializeFarm` (no forma parte de
sus cuentas); su filtro se aplica en el primer `Deposit`/`Withdraw`/`Exit`. Un stake mint con
extensión peligrosa nunca puede depositarse con éxito.

### 5. Mints con autoridades (freeze, permanent delegate en SPL clásico, etc.)
El programa no puede impedir que el emisor de un mint SPL Token congèle cuentas o que un
delegado actúe; para Token-2022 las extensiones que dan esas capacidades están rechazadas
(excepto `DefaultAccountState`… que también está rechazada, tipo 6). Si el emisor congela la
cuenta de un usuario o un vault, las CPI fallan y las operaciones se bloquean, pero la
contabilidad sigue siendo solvente: el stake sigue en el stake vault y cada posición conserva
su `amount`; si se descongela, `Exit` devuelve el stake exacto. No es un vector de robo del
protocolo, es riesgo del token aceptado. Documentado como fuera de la garantía formal.

### 6. Extensiones que alteran importes (transfer fee, interest)
Rechazadas por `checkToken` (tipo 1 y 10, entre otras). El diseño asume transferencias
`TransferChecked` exactas; sin fee ni redondeo del token. Documentado en `AUDIT.md` §4.

### 7. Reentrancy
Las instrucciones sólo invocan al token program validado (`tokenKind` = SPL Token o
Token-2022; cualquier otro → `incorrectProgramId`). No hay cuenta de usuario arbitraria como
programa. SPL Token clásico no ejecuta callbacks. Token-2022 con transfer hooks está rechazado.
No hay estado intermedio persistido antes de la CPI que un callback pudiera aprovechar
(Solana además revierte todo si la CPI falla). No aplica.

### 8. Spam de cuentas y recursos
Abrir granja exige firmar la cuenta nueva y pagar rent; crear posición exige firmar la cuenta
posición (si es nueva) y rent; ninguna instrucción recorre cuentas no pasadas ni listas
globales. Un atacante no puede encarecer las operaciones de otros usuarios salvo por congestión
de red (vector 2). No hay límite de posiciones por dueño; cada una cuesta su rent.
`MAX_ACCOUNTS` de cada instrucción está fijado por el programa (8 u 1 según tabla).

### 9. Cuentas de token especiales en vaults
`checkVault` comprueba: owner program SPL Token/Token-2022, longitud 165 (o 170 con extensión
7 = immutable owner), dueño = autoridad PDA (`requireKey auth`), sin delegado (u32 72 == 0),
state == initialized (u8 108 == 1), sin is-native ni delegated amount (u32 109 == 0), sin close
authority (u32 129 == 0). Errores `Custom(5)` (`badVault`) / `Custom(4)` si coinciden los dos
vaults. Las cuentas de usuario sólo deben medir ≥165 bytes y pertenecer al firmante
(`Custom(8)`), como corresponde a una cuenta de token de usuario.

### 10. Confusión de cuentas
Cada instrucción valida: farm owner program + size + magic; posición owner program + size +
magic + farm + owner; vault key contra el registro de la granja; user token owner contra el
firmante; mint/token program contra los esperados. Errores 1/2/3 y pruebas deterministas en
`refusal_tests` (vault equivocado, posición de otra granja, dueño que no es, instrucción
desconocida, datos inválidos, harvest mal formado). Cubierto.

### 11. Redondeo
`acc` se calcula en punto fijo `S = 2^64−1`; `accrue` añade `⌊r·S/total⌋ / S` y `settle` paga
`⌊amount·(acc−mark)/S⌋`. `earned_split` demuestra que el reparto por tramos es exacto con
redondeo hacia abajo a favor del vault; `fixed_point_step` que la aritmética en dos palabras no
pierde ni gana nada; `earned_mono_*` que es monótono. Las pruebas LiteSVM comparan `paid` exacto
en claim y el fuzz compara cada estado. Cubierto.

### 12. Límite de recompensas
`reach_rewards_bounded`: `paid + Σ owed ≤ rate·(stop−start)` en todo estado alcanzable, con
cualquier secuencia de slots y acciones. `claim_twice_second_zero` evita doble pago en el mismo
slot. `reward_vault + paid = budget` se comprueba en cada paso del fuzz y en el cliente
(`verify`). Cubierto.

### 13. Salida garantizada
`withdraw_succeeds` (todo `amt ≤ stake`) y `exit_always_succeeds` / `exit_pays_stake` no
dependen de la lógica de recompensas: `EmergencyExit` sólo hace `total -= amount`, pone
`amount = 0` y transfiere `amount` desde el stake vault (que siempre tiene `total == stakeVault`
por `reach_solvent_stake`). Aunque hubiera un error en `acc`, el principal es recuperable.
Cubierto por teoremas y por el fuzz (perfil `total_minimo_rate_max` y los demás).

### 14. Administración
No existe instrucción de admin; `params_immutable` demuestra que ninguna instrucción cambia
`rate/start/stop` ni el presupuesto. `InitializeFarm` sólo puede ejecutarse una vez por cuenta
(`accountAlreadyInitialized`, magic 0), y la granja no tiene autoridad que pueda pausar, subir
comisiones o retirar fondos. Cubierto.

### 15. Capital no reclamado
Al abrir, el presupuesto entero va al reward vault; lo liberado sin nadie en stake no es de
nadie y queda en el vault; `paid` nunca puede exceder el presupuesto. No hay instrucción para
que el fundador recupere lo no reclamado. Es una decisión de diseño (no hay admin) y queda
documentada. Aceptado.

### 16. Depósitos tardíos / flash loans
Al depositar se hace `accrue` hasta `now` y `mark := acc`; una posición nueva no puede cobrar
nada anterior (`earned_mono_acc` y el modelo). Un flash loan que deposite y retire en el mismo
slot paga `0` de recompensas (el slot no avanza y `acc` no cambia), y el stake se devuelve;
sólo cuesta fees. Aceptado / cubierto.

### 17. Upgrade authority
Mientras el programa tenga authority, el operador puede desplegar otro binario. Es un riesgo de
confianza operativa, no cubierto por los teoremas. `scripts/finalize.sh --dry-run` verifica:
hash local == `SHA256SUMS`, hash del binario desplegado (dump) == local, firmante == authority,
y muestra el comando `--final`; con `--execute` ejecuta `set-upgrade-authority --final` (o
`deploy --final` si no existe, con `--fee-payer` = wallet pagadora) y registra en
`logs/finalize.log` el Program ID, el hash en cadena y la ausencia de authority. **No ejecutado**
al 2026-12-17: el mainnet está bloqueado por el keypair de la wallet pagadora `D1fmKWx…Ga7`
(saldo verificado 0.87975932 SOL). Ruta vigente: waiver Lean Client (bug bounty + fair launch),
ver `LEAN_CLIENT_LAUNCH.md`. Mitigación al ejecutarlo: el binario queda fijo para siempre.

### 18. Refinamiento y confianza en el compilador
`Model.lean` reproduce `Program.lean` a mano; `lean-svm` no está verificado y el proyector
`lsk prove` no cubre este tamaño. La evidencia sobre el `.so` es empírica: 102 comprobaciones
deterministas en LiteSVM (incluidos Token-2022 con rechazo y camino de éxito real, y el borde de
`u64::MAX`) y fuzz diferencial de 1 000 000 de pasos con saldos de token y CPI. La política de
extensiones Token-2022 sí tiene demostración en Lean sobre su parser puro (`TokenPolicy.lean`).
El hueco formal que un verificador independiente debe revisar sigue siendo el refinamiento
bytecode ↔ fuente/modelo (y el candidato a prueba de refinamiento parcial de `accrue`).

### Nota de alcance de la verificación externa (ruta Lean Client, 2026-12-17)
El bug bounty de Lean Client (https://proofs.leanclient.app/bounties) paga por **proofs
formales** en Lean sobre el programa o su modelo; **no** cubre bugs de integración, económicos ni
de CPI. Esos vectores (los 18 de este documento) quedan cubiertos por el canal de reporte
tradicional del proyecto, por este análisis y, cuando crezca el TVL, por un bug bounty externo
(Immunefi o similar). La ruta y sus fases están en `LEAN_CLIENT_LAUNCH.md`.
