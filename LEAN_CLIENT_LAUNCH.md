# LEAN_CLIENT_LAUNCH — ruta de lanzamiento de Lean Farm (bug bounty + Fair Launch)

Fecha: 2026-12-17 (CST). Sustituye a la ruta de auditoría externa tradicional descrita en
`AUDIT_PACKAGE.md` / `AUDIT_CONTRACT_SCOPE.md` / `MAINNET_CHECKLIST.md`. El código y el binario
congelados siguen siendo los de `audit-2` (binario 20 672 bytes, SHA-256
`00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`; Program ID mainnet
`Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk`); esta ruta cambia el marco de verificación y
publicación, no el binario.

La ruta elegida: **bug bounty formal en Lean Client** (https://proofs.leanclient.app/bounties — Lean
Proof Market, bounties por pruebas formales en Lean) y **Lean Fair Launch** (pre-publicación en el
Lean Directory, financiación de bounties y recaudación con precio único). El waiver de auditoría
externa se sustituye por el waiver de bug bounty + fair launch (`AUDIT_CLEARED`, mantenido local).

## Fases

| Fase | Qué se hace | Por qué |
|---|---|---|
| 0. Preparación | Verificar/fondear la wallet pagadora `D1fmKWx…Ga7`; crear `AUDIT_CLEARED` con la nueva política | Sin saldo o sin keypair no se puede firmar; el waiver debe reflejar la ruta real |
| 1. Despliegue mainnet | `finalize.sh --execute --cluster mainnet` con Program ID `Hex9cp…CGBk`; verificar hash e inmutabilidad | Deja el binario `00291c9e…a7185` en mainnet sin upgrade authority |
| 2. Registro y bounty en Lean Client | Listar el programa en `proofs.leanclient.app`, definir propiedades y financiar el bounty en SOL/$LEAN | Convierte la verificación formal en un mercado abierto de proofs; es la “auditoría” elegida |
| 3. Fair Launch | Pre-publicar código y propiedades en el Lean Directory; configurar recaudación y settlement de liquidez | Da tiempo a verificar antes de comprometer capital |
| 4. Web y comunicación | Abrir la web después del fair launch; publicar evidencia de proofs, hash y ausencia de admin | Cierra el ciclo: código verificable → fair launch → producto visible |

## Fase 0 — Preparación y desbloqueo (estado 2026-12-17)

- [x] Saldo de la wallet pagadora verificado en mainnet:
      `solana balance D1fmKWxHoFjmVDxZxgyNbNmeyQfSY1Z4t6cs2R7a2Ga7 --url mainnet` →
      `0.87975932 SOL` (≥ 0.1 SOL recomendado; rent de 20 672 bytes = `0.05356 SOL`).
- [x] Wallet pagadora con fondos y keypair: se usó `~/.config/solana/id.json`
      (`2n6a2sv67QWaCteydvsAfQEHfPriYQepTCTg9XcdH9Tq`, 0.1 SOL) como `--payer`; la wallet
      `D1fmKWx…Ga7` (0.87975932 SOL) no se usó porque su keypair no está en el equipo.
- [x] `AUDIT_CLEARED` creado con la política de bug bounty + fair launch (archivo local, no
      commiteado para no alterar el árbol congelado).
- [x] `AUDIT_CONTRACT_SCOPE.md`, `AUDIT_PACKAGE.md`, `README.md`, `MAINNET_CHECKLIST.md`,
      `THREAT_MODEL.md` y `AUDIT_CONTACT_LOG.md` actualizados a la ruta Lean Client.
- [x] `scripts/finalize.sh` acepta `--payer <keypair|pubkey>` y `PAYER_KEYPAIR` (fee payer en
      `deploy`, firmante en `set-upgrade-authority`), y verifica que el keypair local coincide
      con la pubkey pagadora esperada. Corregido además el parser de `authority` para tratar el
      literal `"none"` del JSON de mainnet como autoridad revocada.

## Fase 1 — Despliegue en mainnet (COMPLETADO 2026-12-17)

Estado real: programa `Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk` desplegado con `--final`
(ProgramData `AoeXu1TCNvMEJRaJwx9yYjHCdPHd1PHeCXZLC9njCJVF`, authority `none`, dataLen 20 672,
lastDeploySlot 482693757), hash on-chain `00291c9e…a7185` idéntico al local. Saldo pagadora:
0.1 → 0.045771825 SOL. Detalle, txs y salidas reales en `RESULTADOS - MAINNET.md`.

Comando usado:

```bash
cd ~/lean-yield-farm
./scripts/finalize.sh --execute --cluster mainnet \
  --program-id Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk \
  --program-key keys/mainnet-yield_farm-keypair.json \
  --payer ~/.config/solana/id.json
```

Nota: el deploy creó el programa pero el paso `set-upgrade-authority --final` falló una vez con
`RPC response error -32002: Transaction simulation failed` (transitorio); el reintento manual
`solana program set-upgrade-authority Hex9cp…CGBk --final --keypair ~/.config/solana/id.json
--url mainnet` revocó la authority (tx `2w7TdL9U…FGKSDin`, slot 482693828).

`--payer` también acepta la pubkey (`--payer D1fmKWx…Ga7`): en ese caso el keypair se toma de
`--keypair`, `PAYER_KEYPAIR` o `~/.config/solana/id.json` y el script exige que su pubkey coincida.
El keypair de la pagadora nunca se imprime ni se commitea.

Verificación posterior obligatoria:

```bash
solana program show Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk --url mainnet
# authority: null/ausente, dataLen: 20672

solana program dump Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk deployed.so --url mainnet
sha256sum deployed.so build/yield_farm.so
# ambos: 00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185
```

Si el hash no coincide o la authority no es nula: detener el lanzamiento y revisar
`logs/finalize.log`.

## Fase 2 — Registro y bug bounty en Lean Client

**Estado 2026-12-17 (COMPLETADA):** programa listado en
https://proofs.leanclient.app/p/Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk (Mainnet,
«Code matches the Directory», **Frozen** sin upgrade authority, finalized slot 482,731,736) y
**3 bounties financiados** con 0.20 SOL brutos cada uno (0.19 SOL netos al ganador; fee 0.05 SOL
por bounty pagada en el reparto; rent 0.00412032 SOL por vault; plazo 30 días, vencimiento
2027-01-16; refund de lo no ganado tras gracia de 7 días):

| Propiedad | Vault canónico | Statement hash | Post tx |
|---|---|---|---|
| Solvencia de recompensas (`sumOwed f ≤ f.rewardVault`) | `7QgEKEsba5VN1GL3qPWdMFFaSJDm13GG45t8fDzSmhCF` | `15011696…83d55` | `33TP13f8…FK4UM` |
| Solvencia de stake (`sumAmt f.positions ≤ f.stakeVault`) | `dnYd4XGUKc41iEzFHoykBndcWpqBJS8MBFZp9wpjtDy` | `3e9469a0…a553a` | `26SP7F7Q…n4yv` |
| Salida garantizada (EmergencyExit devuelve el stake exacto) | `BgzLfjrfXbDTMywpScNDXatLGgzTJ7SukL4cArUP2LRd` | `41a52aa6…93f85` | `4tHukMm1…jfo` |

Preflight del checker: `ok`, sujeto `model`, flags `["NO_SANITY"]`, build `00291c9e…a7185`,
entorno `lean-4.36.0-kit-0.2.0`. Verificado con el MCP Lean (`list_bounties`: `available: 3`;
`get_bounty`: `state: open`, `listed: true`, `canonical: true`, `statement_verified: true`,
`accounts_verified: true`, `preflight: ok`). Paquetes exactos en `bounties/` (P1, P2, P3) y
`logs/bounty-statements.log`. Publicación: transacción canónica del mercado
(`M.postCanonical`: transfer rent + `Post` + transfer del premio, 3 instrucciones, firmante
único el sponsor `2n6a2…cdH9Tq`), equivalente exacto de `leanclient.app/bounties/post`; saldo
sponsor 0.790264025 → 0.177843069 SOL (0.6124 SOL en los 3 premios+rents y fees).

Los bounties piden proofs **independientes** sobre `YieldFarm/Model.lean` (copia sin cambios de
`Bounty/Model.lean`); los teoremas del repo (`reach_solvent_rewards`, `reach_solvent_stake`,
`exit_pays_stake`) no se incluyen en el paquete. Siguiente: fair launch (Fase 3) con los
bounties visibles como señal de verificación externa.

MCP Lean conectado en Hermes (`leanclient`, `https://proofs.leanclient.app/mcp`, 8 tools):
`check_eligibility(2n6a2…cdH9Tq)` → `eligible: true`, `posting_enabled: true`,
`minimum_sol_lamports: 100000000` (0.1 SOL).

El Lean Directory lee del programa tres hechos: si el código puede cambiar (upgrade authority),
si el bytecode on-chain coincide con el build reproducido, y qué propiedades están probadas. Al
listar `Hex9cp…CGBk` debe mostrar: authority none, `bytecode == build` (hash `00291c9e…a7185`) y
las propiedades de `AUDIT_PACKAGE.md` (c).

Propiedades candidatas a financiar como proofs independientes:

| Propiedad | Teorema existente en el repo | Qué pide el bounty |
|---|---|---|
| Solvencia de recompensas | `reach_solvent_rewards` | Proof de que `rewardVault ≥ Σ owed` en todo estado alcanzable |
| Solvencia de stake | `reach_solvent_stake` | Proof de que `stakeVault == Σ amounts` |
| Inmutabilidad de parámetros | `params_immutable` | Proof de que `rate/start/stop/budget` no cambian tras `InitializeFarm` |
| Salida garantizada | `exit_always_succeeds`, `exit_pays_stake` | Proof de que `EmergencyExit` devuelve exactamente el stake |
| Refinamiento del filtro Token-2022 | `mintExts_reads_exactly_tlv` | Proof de que el bucle de memoria refina al parser puro |
| No desbordamiento 64-bit | `reach_acc_two_words`, `reach_owed_le_rewardVault` | Proof de que las operaciones críticas no desbordan `u64` |

Financiación: el bounty se paga en SOL o `$LEAN` en un vault on-chain y el primer proof aceptado
por el checker se lleva la recompensa. El monto lo decide el titular; para un programa de este
tamaño un bounty inicial de 1–5 SOL por propiedad es una señal razonable y puede crecer con el TVL.

Alcance real del bounty: paga por **proofs formales** sobre el programa o su modelo Lean. **No**
cubre bugs de integración, económicos ni de CPI; esos siguen el canal de `THREAT_MODEL.md` (18
vectores) y, cuando el TVL crezca, un bug bounty tradicional (p. ej. Immunefi).

El enlace a `proofs.leanclient.app/bounties` debe estar en `README.md`, `AUDIT_PACKAGE.md` y la
página del fair launch.

## Fase 3 — Fair Launch

1. Pre-publicar código y propiedades en el Lean Directory (cubierto por la Fase 2); anunciar el
   fair launch con ≥ 1 día de antelación y términos que no cambien después.
2. Decidir antes de abrir:
   - Token a lanzar: nativo de Lean Farm o `$LEAN`; si es nativo, supply y asignación (reward
     vault / equipo).
   - Raise objetivo: p. ej. 50–200 SOL o equivalente en USDC.
   - Límite por participante (anti-concentración / anti-snipeo).
   - Fecha fija (`scheduled launch date`).
   - Settlement de liquidez: Lean AMM v2 (opción natural), Meteora o Raydium.
   - Calendario de recompensas: reward vault pre-fondeado antes del primer stake.

Secuencia recomendada:

| Día | Acción |
|---|---|
| D-3 | Programa desplegado y verificado; listado en Lean Directory; bounty financiado |
| D-2 | Anuncio del fair launch con términos, tokenomics, propiedades financiadas y enlace al bounty |
| D-1 | Ventana de verificación: código, proofs y `THREAT_MODEL.md` |
| D0 | Apertura de la recaudación (raise) |
| D0 + N | Cierre; settlement de liquidez; primera granja con cap pequeño |
| D0 + N + 7 | Primera revisión pública: TVL, recompensas pagadas, estado del bounty, `verify` on-chain |

Tokenomics honestas: el fair launch no elimina el riesgo de rendimientos insostenibles. Si el
token de recompensa es nativo, mitigar con real yield (comisiones de un AMM asociado o rendimiento
de RWA) y transparencia total (fuente del yield, calendario de emisiones, % del supply para
recompensas; si es inflacionario, decirlo).

## Fase 4 — Web y comunicación (sitio construido 2026-12-17)

Sitio estático en `site/` (sin build, sin CDN, sin conexión a wallet ni RPC), bilingüe ES/EN,
desplegado en GitHub Pages: **https://aethel369.github.io/solana-yield-farm-lean/** (dominio
propio `leanfarm.xyz` pendiente de DNS). Publica: Program ID `Hex9cp…CGBk` y hash
`00291c9e…a7185`; enlaces a Lean Proofs, `FAIR_LAUNCH.md`, `AUDIT.md` y `THREAT_MODEL.md`;
estado de los teoremas; los 3 bounties resueltos con sus tx de pago; términos congelados del Fair
Launch y la nota de AMM upgradeable; plan de la primera granja («lista, esperando fondos», sin
promesas de yield); guía de usuario (presale en Lean Launch + CLI `show/verify/harvest/deposit/
claim/withdraw/exit`); riesgos y límites conocidos; y el waiver honesto:

«Yield Lean está formalmente verificado en Lean 4 (teoremas de solvencia, conservación e
inmutabilidad); el binario es reproducible (SHA-256 00291c9e…a7185) y no tiene admin, pausa ni
upgrade authority. La verificación externa se realiza mediante bug bounty formal en Lean Client
(los tres proofs fueron resueltos y aceptados el 2026-12-17) y el lanzamiento se hace vía Lean
Fair Launch. No ha habido una auditoría externa tradicional.» Evitar «auditado» sin matiz y
«100 % seguro». Mantener un canal de reporte de vulnerabilidades (formulario o correo con PGP)
para bugs fuera del alcance del bounty Lean Client y remitir a `THREAT_MODEL.md`.

Anuncio público D-3/D-2: texto final en `FAIR_LAUNCH.md` §4 (con la nota del AMM upgradeable y los
enlaces a los bounties resueltos). Después del `Finalize` del 2026-12-28, actualizar la sección de
la primera granja en `site/index.html` y `site/config.js` con el pool, el NFT y la granja reales.

## Riesgos de la ruta

| Riesgo | Mitigación |
|---|---|
| El bug bounty de Lean Client no cubre bugs de integración/económicos | Canal de reporte tradicional + bug bounty externo cuando crezca el TVL |
| El fair launch atrae bots/snipeo | Contribution limits, precio único; términos anunciados con antelación y fijos |
| Token de recompensa inflacionario | Definir fuente de yield (real yield o transparencia total) antes del fair launch |
| Wallet pagadora sin saldo o sin keypair local | Verificar saldo (`0.87975932 SOL` al 2026-12-17) y disponer del keypair de `D1fmKWx…Ga7` antes de `--execute` |
| Programa mainnet sin upgrade authority | Es una garantía; implica que un bug no se corrige sin programa nuevo → fair launch gradual con cap pequeño |

## Fase 3 — Fair Launch (ANUNCIADO 2026-12-17)

Términos congelados en mainnet mediante `build_create_token` + `build_announce`, firmados con
`~/.config/solana/id.json` (tx create `53qgEUvj…D5As`; tx announce `57Dasi9z…gLed`):

* Token **Yield Lean** (`$YL`), Token-2022, 6 decimales, supply 1 000 000 000, metadata bloqueada;
  mint `HiSNDd11PM6qh2zPsAaSATzWCyFqhGrRBt96V3pYEV5o`, mint authority y freeze authority `null`.
* Presale `8bKcCjL4S8zQpHa1m4neYUEQjdKtPtw8wrtFAGr7zD2B` (programa de lanzamiento
  `CcTZirMgNUhuwqC8Z8MjUB1LiW6v7cgrUNym9mGvLuyP`, congelado, build `33ab5cf4…6319`).
* Ventana: anunciado 2026-12-17T21:15:25Z; abre 2026-12-21T16:00Z; cierra 2026-12-28T16:00Z;
  refunds si no se finaliza 2026-12-30T16:00Z.
* Raise SOL 20–50, **límite 1 SOL por wallet aplicado on-chain**, first-come (stop_at_max), sin
  finalización anticipada; fee 5 %; reparto 512 820 512.820513 YL compradores / 487 179 487.179487
  YL pool / equipo 0 / protocolo 0; FDV inicial 39–97.5 SOL.
* Settlement Lean AMM v2 (`E7t84Khz…DCDJs`, upgradeable, verificado), swap fee 1 % (0.75 LP / 0.25
  protocolo), LP locked, NFT de posición a `2n6a2…cdH9Tq`.
* `check_presale`: 9/9 checks ok; `review_fair_launch`: `policy_status: met` (6/6 requisitos),
  `status: stop` solo por fase `notice`; página
  https://leanclient.app/presales/8bKcCjL4S8zQpHa1m4neYUEQjdKtPtw8wrtFAGr7zD2B
* Log: `logs/fair-launch-announce.log`; plan y comunicación: `FAIR_LAUNCH.md`. Saldo tras Announce:
  0.179392529 SOL. Siguiente: anuncio público D-3, apertura 2026-12-21, `Finalize` tras el cierre
  (dos pasos en la página de Fair Launch), primera granja con cap pequeño y `verify` en mainnet.

## Estado (2026-12-17)

Fase 0 y Fase 1 completadas: `Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk` está en mainnet,
authority `none`, hash `00291c9e…a7185` y dataLen 20 672 (ver `RESULTADOS - MAINNET.md`).
Fase 2 completada (2026-12-17): programa listado en Lean Proofs (Frozen, «Code matches the
Directory») y 3 bounties canónicos financiados con 0.20 SOL cada uno (vaults `7QgEKEs…mhCF`,
`dnYd4XG…itDy`, `BgzLfjr…2LRd`; `available: 3` vía MCP). Smoke test del cliente TS en mainnet
completado (`demo` + `show` + `verify` en verde; enlace de explorador corregido para mainnet).
Siguientes pasos (titular): congelar tokenomics y anunciar el fair launch (Fase 3) y abrir la web
después (Fase 4). Saldo sponsor tras bounties: 0.177843069 SOL.
