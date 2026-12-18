# FAIR_LAUNCH — Fase 3 de Lean Farm (Lean Launch, mainnet)

Estado: **ANUNCIADO EN MAINNET el 2026-12-17 21:15:25 UTC**. Token «**Yield Lean**» (`$YL`,
`HiSNDd11PM6qh2zPsAaSATzWCyFqhGrRBt96V3pYEV5o`), presale
`8bKcCjL4S8zQpHa1m4neYUEQjdKtPtw8wrtFAGr7zD2B`, ventana 2026-12-21 16:00 UTC → 2026-12-28 16:00 UTC,
raise 20–50 SOL, límite **1 SOL** por wallet (aplicado on-chain), fee 5 %, Lean AMM v2 con LP
bloqueada. Términos congelados por el `Announce`; no se pueden cambiar. Ver evidencia en el
apartado 2.1 y en `logs/fair-launch-announce.log`.
Página pública del Fair Launch (mainnet):
https://leanclient.app/presales/8bKcCjL4S8zQpHa1m4neYUEQjdKtPtw8wrtFAGr7zD2B y
https://proofs.leanclient.app/launch/8bKcCjL4S8zQpHa1m4neYUEQjdKtPtw8wrtFAGr7zD2B/mainnet

## 1. Términos propuestos (congelados si el titular aprueba)

| Parámetro | Valor |
|---|---|
| Token | nuevo mint Token-2022 «**Yield Lean**» (`YL`), 6 decimales, supply 1 000 000 000, metadata (`name`, `symbol`, URI) bloqueada, sin freeze authority, sin extensiones |
| Authority del mint | revocada por `Announce` (nadie podrá acuñar más) |
| Reparto | compradores 512 820 512.820513 YL (51.282 %), pool 487 179 487.179487 YL (48.718 %), equipo 0, protocolo 0; burn por redondeo 0 |
| Raise | SOL; soft cap 20 SOL, hard cap 50 SOL; first-come (`stop_at_max`: al llegar a 50 SOL se dejan de aceptar depósitos; en mainnet se espera al cierre programado para finalizar) |
| Límite por wallet | **1 SOL fijo** (total depositado por wallet en la venta, antes de refunds) → el soft cap exige ≥ 20 wallets y el hard cap ≥ 50 wallets; el límite encarece el sybil pero no lo impide (decisión de producto: acceso más repartido) |
| Ventana | anuncio 2026-12-17; apertura **2026-12-21 16:00 UTC**; cierre **2026-12-28 16:00 UTC** (7 días; ≥ 72 h de aviso) |
| Fee de lanzamiento | 5 % de lo aceptado hasta el hard cap: a 20 SOL → 1 SOL (0.5 treasury + 0.5 buyback), oferta al pool 19 SOL; a 50 SOL → 2.5 SOL (1.25 + 1.25), oferta al pool 47.5 SOL; devoluciones sin fee; el lanzamiento no cobra tokens |
| Venue / pool | Lean AMM v2 (`pool_program` E7t84KhzNoYonT5UmzYKPVvW3WJKazj2Q34A1fhiCDJs), swap fee 1 % (0.75 % LP / 0.25 % protocolo), `LP locked` al finalizar; NFT de posición SPL a `2n6a2sv67QWaCteydvsAfQEHfPriYQepTCTg9XcdH9Tq` con derechos de fee |
| Programa de lanzamiento | `CcTZirMgNUhuwqC8Z8MjUB1LiW6v7cgrUNym9mGvLuyP` (lean_amm_v2, scheduled + wallet caps), congelado (authority none) y bytes == build `33ab5cf42363ced85e0eb4e3f955463edf531f8361429c9340b8fc8c1f636319`, size 73 112 |
| FDV inicial | 39 SOL en el soft cap, 97.5 SOL en el hard cap (precio de venta × supply total) |

Riesgos declarados por la plataforma: Lean AMM v2 es upgradeable (Finalize comprueba el build
pineado; un cambio puede bloquear settlement); Finalize se hace en dos pasos desde la web de Fair
Launch y un settlement fallido/competido puede dejar rent inmovilizado; bots pueden finalizar y
comprar en el mismo bloque; precio no cubierto por proofs.

## 2.1 Ejecución real en mainnet (2026-12-17, salidas en `logs/fair-launch-announce.log`)

| Paso | Resultado |
|---|---|
| `check_eligibility(2n6a2…)` | `eligible: true`, `posting_enabled: true`; `solana program show Hex9cp…` → authority `none`, 20 672 bytes; dump → `00291c9e…a7185`; `CcTZir…LuyP` → authority `none`, 73 112 bytes, dump `33ab5cf4…6319` |
| `plan_presale` mainnet | `ok: true`, `preview_only: false`, `wallet_cap_available: true`, `wallet_cap_sol: "1"`, launch `CcTZirMgNUhuwqC8Z8MjUB1LiW6v7cgrUNym9mGvLuyP`, pool `E7t84Khz…DCDJs` |
| `build_create_token` mainnet → firmado | mint **`HiSNDd11PM6qh2zPsAaSATzWCyFqhGrRBt96V3pYEV5o`** («Yield Lean» / `$YL`); simulación `err null`, −0.00396503 SOL; tx **`53qgEUvjc58v4cDQ2DGPj4vCDYgUUFM62jmykqBBut92J2aDQpw7cBJuSwyDSvyKg7x8t5zfFCHBXMT3BuaDD5As`** (finalized) |
| `build_announce` mainnet → firmado | presale **`8bKcCjL4S8zQpHa1m4neYUEQjdKtPtw8wrtFAGr7zD2B`**; simulación `err null`, −0.00684647 SOL; tx **`57Dasi9zfrVkHpNjoVj2pNNpj9b5BswJhda6D2HmgT5npAHYKNNhC29gt5gCAzSWSM8P2CEp86SbtbrKj8DygLed`** (finalized) |
| `check_presale(mainnet)` | fase `notice` («Not open yet»); token Yield Lean (YL) 6 dec, supply 1e9, Token-2022, **mint_authority null, freeze_authority null**; anunciado 2026-12-17T21:15:25Z; opens 2026-12-21T16:00Z, closes 2026-12-28T16:00Z, refunds 2026-12-30T16:00Z; raise 0 / min 20 / max 50 SOL, **wallet_cap_sol 1, enforced true**, `early_finalization false`, first-come y espera al cierre; reparto 512 820 512.820513 / 487 179 487.179487, team 0, protocol 0, fee 5 %; pool lean_amm_v2 swap 1 % (0.75 LP / 0.25 protocolo), LP locked, NFT de posición a `2n6a2…`; **9/9 checks ok**; `creator_evidence` (CreatorCap: guard de allowance acumulada, cap fijo 1 SOL) |
| `review_fair_launch` (expected mint/launcher, locked LP, wallet cap, revoked authorities, fee ≤ 100 bps) | `policy_status: met` (6/6 requisitos); `status: stop` solo por `phase: notice` («Not open yet»); findings: `amm_upgrade` review (Lean AMM v2 es upgradeable), `directory_launch` unknown en ese snapshot; snapshot finalized slot 482752445; release matched `33ab5cf4…6319`; balances: 1 000 000 000 000 000 base units en la vault == asignación anunciada; quote 6 069 120 lamports (rent); extensiones [18, 19] (metadata pointer + token metadata) |
| `get_token(mainnet, YL)` | Token-2022, 6 dec, supply 1e15 base units, mint/freeze authority null, sin delegate/hook/fee, `warnings: []` |
| Páginas | https://leanclient.app/presales/8bKcCjL4S8zQpHa1m4neYUEQjdKtPtw8wrtFAGr7zD2B (200) y https://proofs.leanclient.app/launch/8bKcCjL4S8zQpHa1m4neYUEQjdKtPtw8wrtFAGr7zD2B/mainnet (200) |
| Saldo | 0.190204029 → **0.179392529 SOL** (gastado 0.0108115 SOL; margen 0.079 sobre el mínimo 0.1 SOL para publicar) |

## 2.2 Ensayo devnet (2026-12-17, sin capital real)

Se ejecutó el flujo completo de creación y anuncio con el MCP Lean (`build_create_token` +
`build_announce`, firmados localmente y enviados por RPC devnet):

| Paso | Resultado |
|---|---|
| `plan_presale` devnet (venue `lean_amm`, v5; sin wallet cap porque devnet no tiene programa cap-enabled) | `ok: true`, `preview_only: false` |
| `build_create_token` devnet (Token-2022, metadata bloqueada) | mint `GqXsCAkS3U8eddBLWaMeeaMRY74NF87jgao4mSct5PCx`, authority de mint `2n6a2…`; tx `2xvRv7PfQMzQHUBt7zhUHZHvwrj3D6A6k2rxwHBRqVYp5jJs8oVc46E3fDKEH2D2fre1xSbi6FZvXn6js67yE4YJ` (finalized); coste −0.00397199 SOL |
| `build_announce` devnet | presale `CiXMzggFmhyjp9J8YyRnQWfwCyqtGYGMCty6MQodb8Sa`; tx `2F36CfjPV1CWhSHUUviJqghk5Qffq8YyANiUMNyigJCg3aSQELw4px3EbGDLxRNFC2QWD9snaenSg1PxumynPZB1` (finalized); coste −0.00684647 SOL |
| `check_presale(CiXMz…b8Sa, devnet)` | fase `notice`; mint authority `null`, freeze `null`; supply 1e9; ventana opens 2026-12-18T16:00Z / closes 2026-12-25T16:00Z (fechas del plan devnet); min 20 / max 50 SOL; wallet cap `null` (v5 no soporta caps); reparto 512 820 512.82 / 487 179 487.18; LP burned; los 8 checks en `ok: true` (programa congelado, bytes == build, mint sin authority ni freeze, vault cubre asignaciones antes de Finalize, LP locked, sin protocolo, aviso original) |
| Página | https://proofs.leanclient.app/launch/CiXMzggFmhyjp9J8YyRnQWfwCyqtGYGMCty6MQodb8Sa/devnet |

Nota: la ventana devnet abre el 2026-12-18 16:00 UTC; la prueba no cubrió `build_buy`/`finalize`
porque el plan devnet se programó para el día siguiente. En mainnet el programa es
`CcTZirMg…LuyP` (sí soporta wallet caps y Lean AMM v2 nativo), como confirmó `plan_presale`.

## 3. Secuencia de ejecución — estado (2026-12-17)

Completado: pasos 1–5 de la secuencia original (confirmación de términos, `plan_presale`,
`build_create_token` → mint `HiSNDd11…EV5o`, `build_announce` → presale `8bKcCjL…D2B`,
`check_presale` 9/9 y `review_fair_launch` con `policy_status: met`). Coste real: 0.0108115 SOL
(saldo 0.179392529 SOL).

Pendiente, por orden:

1. **Anuncio público D-3/D-2** (2026-12-18/19) con el texto de §4 (incluye nota del AMM
   upgradeable, bounties resueltos y enlace a la web).
2. **D-1 (2026-12-20):** re-ejecutar `review_fair_launch` (el `status` seguirá en `stop` hasta
   abrir; comprobar que `directory_launch` pasa de `unknown` a `ok`) y `check_presale`; confirmar
   que las URLs siguen 200.
3. **D0 (2026-12-21 16:00 UTC):** apertura; re-ejecutar `review_fair_launch` (debe dar `go`) y
   anunciar la apertura. Si con la fase abierta sigue `unknown`/`stop`, no anunciar apertura y
   reportar a Lean Client.
4. **D0+N (2026-12-28 16:00 UTC):** cierre; `Finalize` desde la página del Fair Launch (dos pasos,
   ver §8); verificar pool abierto en Lean AMM v2, LP lock, NFT de posición en `2n6a2…` y vault de
   compradores.
5. **Post-cierre:** primera granja (§5) con reward vault pre-fondeado y `verify` en mainnet.
6. **D0+N+7 (2027-01-04):** primera revisión pública (TVL, recompensas, estado de la web y del
   `verify`).

## 4. Comunicación para el D-3/D-2

Título: **Yield Lean ($YL) — Fair Launch del 21 al 28 de diciembre de 2026**

> **Yield Lean** abre su Fair Launch en Lean Launch el lunes 21 de diciembre de 2026 a las 16:00 UTC
> y cierra el 28 de diciembre a las 16:00 UTC.
>
> - Token: **Yield Lean ($YL)** — Token-2022, 6 decimales, supply 1 000 000 000, metadata
>   bloqueada. Mint: `HiSNDd11PM6qh2zPsAaSATzWCyFqhGrRBt96V3pYEV5o` (mint authority y freeze authority
>   **revocadas** en el Announce; sin delegate, hook ni fee).
> - Presale: `8bKcCjL4S8zQpHa1m4neYUEQjdKtPtw8wrtFAGr7zD2B`
>   - https://leanclient.app/presales/8bKcCjL4S8zQpHa1m4neYUEQjdKtPtw8wrtFAGr7zD2B
>   - https://proofs.leanclient.app/launch/8bKcCjL4S8zQpHa1m4neYUEQjdKtPtw8wrtFAGr7zD2B/mainnet
> - Raise en SOL: mínimo 20 SOL, máximo 50 SOL, **límite 1 SOL por wallet** (aplicado on-chain),
>   precio único, first-come (los depósitos paran al llegar al hard cap; la finalización espera al
>   cierre programado). Sin finalización anticipada.
> - Ventana: 2026-12-21 16:00 UTC → 2026-12-28 16:00 UTC. Refunds si no se finaliza: desde
>   2026-12-30 16:00 UTC.
> - Reparto: 51.282 % compradores (512 820 512.820513 YL) · 48.718 % pool (487 179 487.179487 YL)
>   · equipo 0 % · protocolo 0 %. Fee de lanzamiento 5 % (1 SOL en el soft cap, 2.5 SOL en el hard
>   cap: 1.25 tesorería + 1.25 buyback). FDV inicial 39–97.5 SOL.
> - Settlement: Lean AMM v2 (`E7t84KhzNoYonT5UmzYKPVvW3WJKazj2Q34A1fhiCDJs`), swap fee 1 %
>   (0.75 % LP / 0.25 % protocolo), **LP bloqueada permanentemente**, NFT de posición al lanzador.
>
> **Verificación.** Yield Lean está formalmente verificado en Lean 4, con teoremas de solvencia,
> conservación e inmutabilidad; el binario es reproducible (SHA-256
> `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`) y no tiene admin, pausa ni
> upgrade authority: `Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk` (mainnet, authority `none`).
> Tres propiedades críticas —solvencia de recompensas, solvencia de stake y salida garantizada—
> tienen **proof independiente aceptado por Lean Proofs el 2026-12-17, con pago en mainnet**: el
> prover independiente `AL9R2SfbUfzZDUHwkcLCdHB18cPVPvwDwSd1utuzFbMP` (distinto de la wallet del
> proyecto) demostró las tres sobre el **modelo Lean** publicado; el checker de Lean Proofs las
> aceptó tras rechazar su primera submission (faltaba el teorema `Solution.target` en dos y una
> recursión profunda del kernel en la tercera), lo que confirma que el checker es estricto. Los
> proofs son **sobre el modelo Lean, no sobre el bytecode compilado**; el binario cuenta con la
> verificación formal del repo (Overflow, TokenPolicy, `mintExts_reads_exactly_tlv`), el fuzz de
> 1M de pasos con CPI real y el smoke test en mainnet.
> - Recompensas: vault `7QgEKEsba5VN1GL3qPWdMFFaSJDm13GG45t8fDzSmhCF`, pago
>   `5uh1sSDUvaxKsdwk7bdDoAjXcSCcpboqtgnkm7bduv1mpZFzF9PAzsXcbk3NCwaGhuEmgakx6ZuwWhSX7SjajJ3B`
>   — https://leanclient.app/bounties/7QgEKEsba5VN1GL3qPWdMFFaSJDm13GG45t8fDzSmhCF
> - Stake: vault `dnYd4XGUKc41iEzFHoykBndcWpqBJS8MBFZp9wpitDy`, pago
>   `3PwJbdF811pZEHTjaEa7L2NjW9qYWAMNhRWvVq22sEy4UQoiCQop7tmfagsi2Kmqic7eUwvxMSNsm5yTgCmo48Xk`
>   — https://leanclient.app/bounties/dnYd4XGUKc41iEzFHoykBndcWpqBJS8MBFZp9wpitDy
> - Salida garantizada: vault `BgzLfjrfXbDTMywpScNDXatLGgzTJ7SukL4cArUP2LRd`, pago
>   `5MipddV3mFcXnCJc3usMuYNS8CDYwvhPELXug71RVvxQsPJg382fydMK9nrrsSCuauJCptH6rG4MUEGrXAfjJShm`
>   — https://leanclient.app/bounties/BgzLfjrfXbDTMywpScNDXatLGgzTJ7SukL4cArUP2LRd
>
> **No ha habido una auditoría externa tradicional**; la verificación externa se realiza mediante
> bug bounty formal en Lean Client y el lanzamiento se hace vía Lean Fair Launch. Evidencia:
> `bounties/README.md` y `logs/bounty-resolutions.log` del repo.
>
> Código, teoremas, modelo de amenazas (18 vectores) y limitaciones conocidas:
> https://github.com/Aethel369/solana-yield-farm-lean
>
> **Nota sobre el AMM.** El token $YL y el presale son inmutables; el AMM v2 de Lean que recibe la
> liquidez es upgradeable. El LP lock es permanente en términos de retiro, pero la lógica de swap
> del AMM podría cambiar si Lean Client publica un upgrade.
>
> **Riesgos.** El token no promete rendimiento. El raise (20–50 SOL) va al pool del AMM, no a un
> reward vault: la primera granja se financiará aparte. Un límite de 1 SOL por wallet no impide
> sybil. El precio no está cubierto por los proofs. Invertir conlleva riesgo de pérdida.
>
> **La granja no está operativa todavía.** El Fair Launch es para el token $YL y la liquidez del
> AMM, no para el reward vault de una granja. La primera granja se abrirá después del cierre con
> fondos aparte (USDC o LST, reward vault pre-fondeado); comprar $YL no equivale a hacer stake.
>
> **El Finalize del 28-dic:** debe hacerse desde el **mismo navegador/dispositivo y la misma
> wallet** usados para el Announce, sin borrar los datos del navegador entre el 17 y el 28 de
> diciembre (el paso de preparación guarda un diario en IndexedDB que el segundo paso consume).
> Si se cambia de dispositivo, copiar el perfil del navegador completo (el diario no se sincroniza
> con la cuenta) o hacer el Finalize desde el equipo original.
>
> **Dominio:** `leanfarm.xyz` está en configuración; la URL oficial actual es
> https://aethel369.github.io/solana-yield-farm-lean/ (se migrará sin cambiar términos).
>
> Web: https://aethel369.github.io/solana-yield-farm-lean/ · X: https://x.com/Yield_Lean

Canales: X/Twitter, Discord y Telegram. Fijar el anuncio con fecha y hora; no cambiar términos
después.

## 5. Primera granja (D0+N, configuración conservadora)

* Stake token: USDC (o LST como mSOL/JitoSOL); no pares volátiles. Requiere conseguir el token y
  fondear `2n6a2…` (o la wallet operadora) con el presupuesto de recompensas.
* Presupuesto de recompensas: pequeño (p. ej. 100–500 USDC equivalentes), pre-fondeado en el
  reward vault antes de abrir; duración 30–90 días; rate transparente y calendario público.
* Sin admin: el cap por posición no existe en el programa; el "cap" es social (comunicación) o
  usando una granja por fase con presupuesto pequeño. Documentar que no hay pausa ni retiro.
* Verificación obligatoria antes de anunciar: `node dist/index.js verify <FARM_PUBKEY>` en mainnet
  (registrar en `logs/verify-mainnet.log`), tras crear la granja y depositar de prueba.
* Monitoreo: cron cada 5–10 min con `verify <farm>` (Fase 4/5).

## 6. Decisiones del titular (congeladas el 2026-12-17)

1. Token nuevo «**Yield Lean**» ($YL, Token-2022, 1 000 000 000).
2. Raise 50 SOL con soft cap 20 SOL (se mantiene; no es raise fijo).
3. Límite por wallet **1 SOL fijo**, first-come (`stop_at_max`); se acepta el coste de sybil a
   cambio de reparto más amplio (≥20 wallets para el soft cap, ≥50 para el hard cap).
4. Venue Lean AMM v2 con LP bloqueada.
5. Apertura 2026-12-21 16:00 UTC, ventana 7 días (cierre 2026-12-28 16:00 UTC).

Los términos quedan fijados por el `Announce` en mainnet; no se pueden cambiar después.

## 7. Sitio web (`site/`, 2026-12-17)

Sitio estático (sin build, sin CDN, sin wallet, sin RPC): `site/index.html`, `site/styles.css`,
`site/config.js` y `site/app.js`. Contenido:

* Hero con direcciones (programa, mint, presale), botones de copiar y contador de fases calculado
  en el navegador (`notice` → `open` → `closed` → `refund`) con `opens` 2026-12-21T16:00Z,
  `closes` 2026-12-28T16:00Z, `refunds` 2026-12-30T16:00Z.
* Verificación: 6 teoremas clave, hechos on-chain (authority `none`, hash del build, sin admin ni
  pausa), waiver honesto y comandos para reproducir el binario y `verify` una granja.
* Fair Launch: términos congelados, reparto 51.282 / 48.718 %, y las 4 notas (AMM upgradeable,
  cap 1 SOL / sybil, Finalize permisionless, precio fuera de los proofs).
* Bounties: los 3 resueltos con vault, verdict hash y tx de pago enlazados.
* Primera granja: estado «lista, esperando fondos» y opciones de yield sin promesas.
* Guía de usuario (presale en Lean Launch + CLI del repo) y riesgos/límites conocidos.
* Bilingüe ES/EN con conmutador (`localStorage`), responsive (verificado a 1280 y 390 px) y
  `site/README.md` con instrucciones de actualización y despliegue.

Desplegado en GitHub Pages desde `main` / `/site`:
**https://aethel369.github.io/solana-yield-farm-lean/** (dominio propio `leanfarm.xyz` pendiente
de DNS; añadir `site/CNAME` al configurarlo). Antes de anunciar la apertura: re-ejecutar
`review_fair_launch` y actualizar `site/config.js` si cambia algún dato.

## 8. Preparación del Finalize (2026-12-28 16:00 UTC)

* El Finalize de Lean AMM v2 se hace **desde la página del presale** en dos pasos (preparar +
  finalizar). Se abre cuando el reloj on-chain llega al cierre (2026-12-28 16:00 UTC) y el mínimo
  de 20 SOL está cubierto; si no, los refunds se abren el 2026-12-30 16:00 UTC.
* **Mismo navegador/dispositivo y misma wallet (crítico):** usar el mismo navegador, dispositivo y
  wallet que se usaron para el Announce, **sin borrar los datos del navegador entre el 2026-12-17 y
  el 2026-12-28**, y sin modo incógnito ni limpieza de sitio. El paso de preparación guarda un
  diario en IndexedDB de `leanclient.app` (cuentas nuevas: pool, posición, NFT, wSOL) que el segundo
  paso consume; si se usa otro navegador/dispositivo o se borran los datos, el Finalize puede
  fallar. IndexedDB no se sincroniza con la cuenta: si hay que cambiar de equipo, copiar el perfil
  completo del navegador (p. ej. `~/.config/chromium` o `~/.mozilla/firefox/<perfil>`) o hacer el
  Finalize desde el equipo original. Hacer copia de seguridad del perfil antes del 28-dic.
  Usar el perfil con la wallet que controla `2n6a2…cdH9Tq` (el NFT de posición está fijado a esa
  wallet; cualquier wallet puede pagar, pero el NFT va a `2n6a2…`).
* **Rent (calculado con `scripts/finalize-rent.py`, `logs/finalize-rent-calc.log`):** el paso 1
  crea pool (1024 B), position (320 B), NFT (82 B), wsol (165 B) y 2 ATAs (165 B) →
  **0.006924175 SOL**; el paso 2 crea el vault quote (165 B) y el ATA del pool authority del mint
  (170 B) → **0.001521825 SOL**. **Total rent 0.008446 SOL** (8 446 000 lamports); `maxRentLamports`
  recomendado 42 230 000 (0.04223 SOL, ~5×). Con 0.179392529 SOL en `2n6a2…` sobran ~0.1709 SOL
  tras rent y fees: **alcanza sin fondear ni usar `D1fmKWx…Ga7` como payer**; no gastar nada con
  `2n6a2…` hasta el Finalize. Si se prefiere usar `D1fmKWx…Ga7` (0.8797 SOL) como fee payer, el
  NFT de posición sigue yendo a `2n6a2…cdH9Tq` (lpDest congelado en el Announce).
* **Comprobación posterior** (registrar en `logs/finalize-presale.log`): `check_presale` →
  fase `claim`/`Launched`; pool abierto en Lean AMM v2; LP lock; NFT de posición en
  `2n6a2…cdH9Tq`; vault de compradores con los YL reclamables; `review_fair_launch` sin findings
  de policy.
* Si el Finalize falla o nadie lo ejecuta antes del 2026-12-30 16:00 UTC: documentar el incidente,
  comunicar y preparar los refunds (misma página).

