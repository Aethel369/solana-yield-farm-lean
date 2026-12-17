# Bounties de verificación formal de Lean Farm (Lean Proof Market, mainnet)

Financiados el **2026-12-17** por `2n6a2sv67QWaCteydvsAfQEHfPriYQepTCTg9XcdH9Tq` (sponsor) en
el mercado `AE7m5Xh5aSFEBLsxV2Jukm87yswsC7QnNAt8iSvLkJEj` (config
`FoLVhzvueKk3xpR9VbmbfhmkVwzEYwh1Y17s11ADEPVW`), programa
`Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk`, build
`00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185` (20 672 bytes), entorno
`lean-4.36.0-kit-0.2.0`. Cada vault: **0.20 SOL** brutos; la fee del mercado es el 5 % (0.01 SOL),
así que el ganador recibe **0.19 SOL**; depósito de rent 0.00412032 SOL; plazo de 30 días;
vencimiento **2027-01-16 ~20:29 UTC** (refund disponible tras gracia de 7 días, ~2027-01-23).
Preflight `ok`, sujeto `model`, flags `["NO_SANITY"]` (sin `Bounty/Sanity.lean`; no trivial ni
refutado).

| Slot | Propiedad (`def Bounty.Target : Prop`) | Statement hash | Vault canónico (página) | Post tx |
|---|---|---|---|---|
| P1 | Solvencia de recompensas: `∀ f, Reach f → sumOwed f ≤ f.rewardVault` | `15011696b9861a1833b0afadbb7ab4d8360504347a4d89667ce8d6b526d83d55` | `7QgEKEsba5VN1GL3qPWdMFFaSJDm13GG45t8fDzSmhCF` — https://leanclient.app/bounties/7QgEKEsba5VN1GL3qPWdMFFaSJDm13GG45t8fDzSmhCF | `33TP13f8oNp86XbG8a69PLCJV7Sx9km2KQpYyddxcY6ggDiyCGDAiiAYoHTwQiGL68Z4w5Fi8TSo5ArtvLDFK4UM` (slot 482739676) |
| P2 | Solvencia de stake: `∀ f, Reach f → sumAmt f.positions ≤ f.stakeVault` | `3e9469a0feaf91e3e3260040eaa647ce66df3f52e7294801fef2da67718a553a` | `dnYd4XGUKc41iEzFHoykBndcWpqBJS8MBFZp9wpitDy` — https://leanclient.app/bounties/dnYd4XGUKc41iEzFHoykBndcWpqBJS8MBFZp9wpitDy | `26SP7F7QhWMng8Tt4AGwDAzAaJ5z6UE1YsejRwaGNd44dMedKgTrCp74d8aBBSc8X61Bfh1TED1Xn97fkJQAn4yv` (slot 482739687) |
| P3 | Salida garantizada: `EmergencyExit` con éxito devuelve exactamente `p.amount`, baja `total`/`stakeVault` y no toca `acc`, `last`, `paid`, `rewards` | `41a52aa6f28f33a2918b6782086e10bb8ffd4bc4ab17f28adabf64c6cdf93f85` | `BgzLfjrfXbDTMywpScNDXatLGgzTJ7SukL4cArUP2LRd` — https://leanclient.app/bounties/BgzLfjrfXbDTMywpScNDXatLGgzTJ7SukL4cArUP2LRd | `4tHukMm1xYJkyLwHFWrAxiTLTcYxhErUpDbuhQ5MmP8Yp5mkwdCo4sLgnmedfAbexGappH8dW7jigUhjbpxnjfo` (slot 482739700) |

Los tres paquetes exactos están en `P1.tar.gz`, `P2.tar.gz`, `P3.tar.gz` (y sus SHA-256 en
`SHA256SUMS`). Cada uno contiene `Bounty.lean`, `Bounty/Model.lean` (copia sin cambios de
`YieldFarm/Model.lean` del commit `40b66a2`), `README.md`, `bounty.json` (con
`verify: {repo, commit}`) y `program.so`. El statement hash es el SHA-256 del manifiesto
`<sha256>  <ruta>\n` ordenado por bytes de ruta (misma regla que el checker).

Verificación pública (MCP Lean conectado en Hermes, `https://proofs.leanclient.app/mcp`):
`list_bounties(program=Hex9cp…CGBk)` → `available: 3`; `get_bounty(<vault>)` →
`state: open`, `listed: true`, `canonical: true`, `preflight: ok`, `accounts_verified: true`,
`statement_verified: true`, `reward.gross 0.2 SOL`. `get_statement(<vault>)` devuelve
`Bounty.lean` con `expected: Solution.target : Bounty.Target`.

Nota de procedimiento: la publicación se hizo con una transacción canónica del mercado firmada
localmente (`createAccount` no; `M.postCanonical`: transfer de rent + `Post` + transfer del
premio, 3 instrucciones, único firmante el sponsor), replicando exactamente lo que construye el
formulario de `leanclient.app/bounties/post`. Un primer intento con vault aleatorio y
`createAccount` quedó fuera del índice del Directory (no canónico); se cancelaron los tres
vaults (`sponsorSigns`, sin submissions ni receipts) y se recuperó el premio y el rent.

Solución (para quien tome un bounty): probar el `Bounty.Target` en `Solution.lean` usando sólo
`propext`, `Classical.choice`, `Quot.sound`; los teoremas equivalentes ya existen en
`YieldFarm/Theorems.lean` del repo (`reach_solvent_rewards`, `reach_solvent_stake`,
`exit_pays_stake`) como referencia del enunciado, pero no se incluyen en el paquete para que la
prueba sea independiente.

## Resolución (2026-12-17)

Los tres bounties fueron **resueltos y pagados** el mismo día (`state: closed`, `how: released`,
`listed: false`; por eso `list_bounties` ya devuelve `available: 0`). Evidencia en
`logs/bounty-resolutions.log`; resumen (`/api/bounties?program=Hex9cp…CGBk`):

| Bounty | Vault | Cerrado (UTC) | Premio | Fee | Tx de pago | Prover |
|---|---|---|---|---|---|---|
| Solvencia de recompensas (modelo) | `7QgEKEsba5VN1GL3qPWdMFFaSJDm13GG45t8fDzSmhCF` | 2026-12-17T20:57:40Z | 0.19 SOL | 0.01 | `5uh1sSDUvaxKsdwk7bdDoAjXcSCcpboqtgnkm7bduv1mpZFzF9PAzsXcbk3NCwaGhuEmgakx6ZuwWhSX7SjajJ3B` | `AL9R2SfbUfzZDUHwkcLCdHB18cPVPvwDwSd1utuzFbMP` |
| Solvencia de stake (modelo) | `dnYd4XGUKc41iEzFHoykBndcWpqBJS8MBFZp9wpitDy` | 2026-12-17T20:45:21Z | 0.19 SOL | 0.01 | `3PwJbdF811pZEHTjaEa7L2NjW9qYWAMNhRWvVq22sEy4UQoiCQop7tmfagsi2Kmqic7eUwvxMSNsm5yTgCmo48Xk` | `AL9R2SfbUfzZDUHwkcLCdHB18cPVPvwDwSd1utuzFbMP` |
| Salida garantizada (modelo) | `BgzLfjrfXbDTMywpScNDXatLGgzTJ7SukL4cArUP2LRd` | 2026-12-17T20:43:30Z | 0.19 SOL | 0.01 | `5MipddV3mFcXnCJc3usMuYNS8CDYwvhPELXug71RVvxQsPJg382fydMK9nrrsSCuauJCptH6rG4MUEGrXAfjJShm` | `AL9R2SfbUfzZDUHwkcLCdHB18cPVPvwDwSd1utuzFbMP` |

Cada bounty recibió 2 submissions del mismo prover: la primera fue rechazada por el checker
(las dos primeras: «no theorem Solution.target»; la tercera: recursión del kernel en la línea 57
sin `set_option maxRecDepth`) y la segunda fue aceptada (`verdict: accepted`) y pagada.
`verdict_hash` aceptados: P1 `fe88d4a9…57d1`, P2 `b6c6b120…65e9`, P3 `5c5151f3…bc3f`. El
ganador cobró 0.57 SOL en total; la plataforma 0.03 SOL de fee.
