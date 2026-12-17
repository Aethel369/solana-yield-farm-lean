# FAIR_LAUNCH — Fase 3 de Lean Farm (Lean Launch, mainnet)

Estado: **parámetros preparados y ensayados en devnet; Announce en mainnet PENDIENTE de la
confirmación del titular** (la ejecución on-chain crea el token y fija los términos para siempre).
Fecha de preparación: 2026-12-17 (CST). Plan validado con `plan_presale` del MCP Lean
(`ok: true`, `preview_only: false`, `wallet_cap_available: true`).
Enlace de borrador (revisar antes de firmar):
https://leanclient.app/presales/new#draft=eyJhbW1WMkZlZXMiOiJBQUFBQUlDV21BQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUEiLCJtaW50TW9kZSI6MCwiY3VzdG9tVG9rZW4iOmZhbHNlLCJ3YWxsZXRDYXBCcHMiOjAsInYiOjUsInF1b3RlIjowLCJ3YWxsZXRDYXAiOiI1IiwiY2x1c3RlciI6Im1haW5uZXQtYmV0YSIsInRtIjp7Im1vZGUiOiJuZXciLCJuYW1lIjoiTGVhbiBGYXJtIiwic3ltYm9sIjoiRkFSTSIsInVyaSI6IiIsImRlY2ltYWxzIjoiNiIsInN1cHBseSI6IjEwMDAwMDAwMDAiLCJwcm9ncmFtIjoiMjAyMiIsImxvY2siOnRydWV9LCJ0ZWFtUGN0IjoiMCIsInRlYW0iOiIiLCJzb2Z0IjoiMjAiLCJoYXJkIjoiNTAiLCJ2ZW51ZSI6NCwic3RhcnQiOjE3OTc4Njg4MDAsImVuZCI6MTc5ODQ3MzYwMCwiZmlsbCI6MSwibHAiOjAsImxwVG8iOiJtZSIsImxwT3RoZXIiOiIiLCJ0aWVyIjpudWxsLCJkZmVlIjoiMSIsImFudGkiOmZhbHNlLCJhU3RhcnQiOiIyNSIsImFNaW4iOiIxMCIsImR5biI6ZmFsc2UsInFPbmx5IjpmYWxzZX0

## 1. Términos propuestos (congelados si el titular aprueba)

| Parámetro | Valor |
|---|---|
| Token | nuevo mint Token-2022 «Lean Farm» (`FARM`), 6 decimales, supply 1 000 000 000, metadata (`name`, `symbol`, URI) bloqueada, sin freeze authority, sin extensiones |
| Authority del mint | revocada por `Announce` (nadie podrá acuñar más) |
| Reparto | compradores 512 820 512.820513 FARM (51.282 %), pool 487 179 487.179487 FARM (48.718 %), equipo 0, protocolo 0; burn por redondeo 0 |
| Raise | SOL; soft cap 20 SOL, hard cap 50 SOL; first-come (`stop_at_max`: al llegar a 50 SOL se dejan de aceptar depósitos; en mainnet se espera al cierre programado para finalizar) |
| Límite por wallet | 5 SOL fijos (total depositado por wallet en la venta, antes de refunds) |
| Ventana | anuncio 2026-12-17; apertura **2026-12-21 16:00 UTC**; cierre **2026-12-28 16:00 UTC** (7 días; ≥ 72 h de aviso) |
| Fee de lanzamiento | 5 % de lo aceptado hasta el hard cap: a 20 SOL → 1 SOL (0.5 treasury + 0.5 buyback), oferta al pool 19 SOL; a 50 SOL → 2.5 SOL (1.25 + 1.25), oferta al pool 47.5 SOL; devoluciones sin fee; el lanzamiento no cobra tokens |
| Venue / pool | Lean AMM v2 (`pool_program` E7t84KhzNoYonT5UmzYKPVvW3WJKazj2Q34A1fhiCDJs), swap fee 1 % (0.75 % LP / 0.25 % protocolo), `LP locked` al finalizar; NFT de posición SPL a `2n6a2sv67QWaCteydvsAfQEHfPriYQepTCTg9XcdH9Tq` con derechos de fee |
| Programa de lanzamiento | `CcTZirMgNUhuwqC8Z8MjUB1LiW6v7cgrUNym9mGvLuyP` (lean_amm_v2, scheduled + wallet caps), congelado (authority none) y bytes == build `33ab5cf42363ced85e0eb4e3f955463edf531f8361429c9340b8fc8c1f636319`, size 73 112 |
| FDV inicial | 39 SOL en el soft cap, 97.5 SOL en el hard cap (precio de venta × supply total) |

Riesgos declarados por la plataforma: Lean AMM v2 es upgradeable (Finalize comprueba el build
pineado; un cambio puede bloquear settlement); Finalize se hace en dos pasos desde la web de Fair
Launch y un settlement fallido/competido puede dejar rent inmovilizado; bots pueden finalizar y
comprar en el mismo bloque; precio no cubierto por proofs.

## 2. Ensayo real en devnet (2026-12-17, sin capital real)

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

## 3. Secuencia para ejecutar en mainnet (cuando el titular dé el go)

Coste estimado en SOL: ~0.004 (crear mint + metadata) + ~0.007 (rent de la cuenta de launch y
ATAs) + fees ≈ **0.012 SOL** (el saldo actual de `2n6a2…` es 0.177843069 SOL, suficiente).

1. Confirmar los 5 parámetros de §1 (token/supply, raise, límite, venue, fecha).
2. `plan_presale` mainnet con esos parámetros → revisar `ok: true`, `preview_only: false`,
   `wallet_cap_available: true`, `swap_fee`, `token_controls`.
3. `build_create_token` (Token-2022, `lock_metadata: true`) → firmar con `~/.config/solana/id.json`
   → confirmar; anotar el mint en `FAIR_LAUNCH.md`.
4. `build_announce` con ese mint y los términos → simular (`simulation.error == null`), revisar
   programas/accounts y firmar → confirmar; el mint authority queda revocado y el supply completo
   depositado (48.72 % al pool, 51.28 % a compradores).
5. `review_fair_launch(<presale>, expected_mint, expected_launcher, require_locked_lp: true,
   require_wallet_cap: true, require_revoked_authorities: true, max_opening_fee_bps: 100)` →
   `check_presale` → guardar salida en `logs/fair-launch-announce.log`; publicar página y mint.
6. Anuncio público (D-3/D-2) con términos fijos. D-1: ventana de verificación (código, proofs,
   bounties, `THREAT_MODEL.md`, `FAIR_LAUNCH.md`).
7. D0 (2026-12-21 16:00 UTC): apertura. D0+N (2026-12-28 16:00 UTC): cierre; cualquier wallet
   puede llamar `Finalize` en la página de Fair Launch (dos pasos, con rent de cuentas nuevas);
   comprobar pool abierto, LP locked y NFT de posición en `2n6a2…`.
8. D0+N: primera granja con cap pequeño (ver §5) y `node dist/index.js verify <farm>` en mainnet →
   `logs/verify-mainnet.log`.
9. D0+N+7 (2027-01-04): primera revisión pública (TVL, recompensas pagadas, estado de bounties,
   verify on-chain).

## 4. Comunicación (borrador para publicar el D-3)

Título: **Lean Farm — Fair Launch el 21 de diciembre de 2026 (16:00 UTC)**

> Lean Farm abre su Fair Launch en Lean Launch el lunes 21 de diciembre de 2026 a las 16:00 UTC
> (cierre: 28 de diciembre, 16:00 UTC). Token: $FARM (Token-2022, supply 1 000 000 000, metadata
> bloqueada, mint authority revocada en el anuncio). Raise en SOL: mínimo 20 SOL, máximo 50 SOL,
> límite de 5 SOL por wallet, precio único para todos, first-come al llegar al hard cap. Reparto:
> 51.28 % para compradores, 48.72 % al pool de liquidez de Lean AMM v2 (LP bloqueada); equipo 0 %.
> Fee de lanzamiento 5 % sobre lo aceptado (la plataforma); devoluciones sin fee si no se alcanza
> el mínimo. Pool con fee de swap del 1 % (0.75 % LP / 0.25 % protocolo).
>
> Lean Farm es un protocolo de yield farming permissionless en Solana, formalmente verificado en
> Lean 4 (solvencia de recompensas y de stake, inmutabilidad de parámetros, salida garantizada,
> filtro Token-2022), con binario reproducible `00291c9e…a7185`, sin admin, sin pausa y sin
> upgrade authority: `Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk` (mainnet). La verificación
> externa se realiza mediante bug bounty formal en Lean Client — tres bounties abiertos de 0.20
> SOL cada uno en https://proofs.leanclient.app/p/Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk —
> y el lanzamiento se hace vía Lean Fair Launch. **No ha habido una auditoría externa
> tradicional.** Código, teoremas, modelo de amenazas (18 vectores) y limitaciones conocidas:
> https://github.com/Aethel369/solana-yield-farm-lean
>
> El token no promete rendimiento. Las recompensas de la primera granja se financiarán con
> [fuente a confirmar: yield real del AMM / token nativo con calendario transparente] y el reward
> vault se pre-fondeará antes de abrir el stake. Invertir conlleva riesgo de pérdida.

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

## 6. Decisiones pendientes del titular (bloquean el paso 2)

1. Token nuevo «Lean Farm» ($FARM, 1 000 000 000, Token-2022) o reutilizar $LEAN.
2. Raise 50 SOL (soft 20 / hard 50) u otra cifra.
3. Límite por wallet 5 SOL fijos, first-come (recomendado) o pro-rata / sin límite.
4. Venue Lean AMM v2 (recomendado) o Raydium CPMM / Meteora.
5. Fecha fija 2026-12-21 16:00 UTC con 7 días de ventana, u otra.

Hasta confirmación, no se ha creado ningún token ni anuncio en mainnet.
