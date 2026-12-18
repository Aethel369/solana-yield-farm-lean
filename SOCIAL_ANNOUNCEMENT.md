# Anuncio en X — @Yield_Lean (primeros tweets / hilo del Fair Launch)

Cuenta: https://x.com/Yield_Lean (creada en dic 2026, sin tweets previos al 2026-12-17).
Estado: **pendiente de autenticación** (xurl instalado sin app OAuth; el navegador no tiene sesión
en X). Publicar en cuanto el titular inicie sesión. No editar términos ni fechas después.

Estilo: español (hilo principal). Versión EN al final para respuestas/cita.

---

## Hilo ES (7 tweets, cada uno ≤ 280 caracteres)

**1/7**
Yield Lean ($YL) — Fair Launch: 21 dic 16:00 UTC → 28 dic 16:00 UTC.

Farming permissionless en Solana, verificado formalmente en Lean 4. Sin admin, sin pausa, sin upgrade authority.

Hilo corto con lo verificado, lo que NO está probado y los riesgos. 🧵

**2/7**
Qué es: granjas permissionless (abrir, depositar, cosechar, reclamar, retirar, EmergencyExit).

Teoremas en Lean 4: solvencia de recompensas y de stake, salida garantizada, parámetros inmutables, sin overflow, filtro Token-2022.

Código y pruebas: https://github.com/Aethel369/solana-yield-farm-lean

**3/7**
Programa en mainnet: Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk
· upgrade authority: none
· binario reproducible (SHA-256 00291c9e…a7185)

Nadie puede cambiarlo: no hay admin ni pausa.

**4/7**
Verificación externa: 3 bounties formales en Lean Proofs, resueltos y pagados el 17-dic (0.19 SOL cada uno a un prover independiente).

⚠️ Los proofs son sobre el MODELO Lean publicado, no sobre el bytecode compilado. No ha habido auditoría externa tradicional.

**5/7**
Fair Launch (términos congelados on-chain):
· Token $YL, Token-2022, 1e9 supply, mint/freeze revocadas
· 20–50 SOL, límite 1 SOL por wallet, first-come
· 51.282 % compradores / 48.718 % pool, fee 5 %
· Pool Lean AMM v2, LP bloqueada
· FDV inicial 39–97.5 SOL

**6/7**
Antes de participar:
· AMM v2 upgradeable; token y presale inmutables
· El cap de 1 SOL no evita sybil (≥20 wallets al soft cap, ≥50 al hard)
· Granja NO operativa aún: el raise va al pool del AMM, no al reward vault
· Sin rendimiento prometido; el precio no lo cubren los proofs

**7/7**
Presale: https://leanclient.app/presales/8bKcCjL4S8zQpHa1m4neYUEQjdKtPtw8wrtFAGr7zD2B
Proofs: https://proofs.leanclient.app/launch/8bKcCjL4S8zQpHa1m4neYUEQjdKtPtw8wrtFAGr7zD2B/mainnet
Web: https://aethel369.github.io/solana-yield-farm-lean/

Finalize: 28-dic, desde el mismo navegador/dispositivo y wallet del Announce, sin borrar datos del navegador.

leanfarm.xyz en configuración.

---

## Versión EN (7 tweets)

**1/7**
Yield Lean ($YL) — Fair Launch: 21 Dec 16:00 UTC → 28 Dec 16:00 UTC.

Permissionless yield farming on Solana, formally verified in Lean 4. No admin, no pause, no upgrade authority.

Short thread: what is verified, what is NOT, and the risks. 🧵

**2/7**
What it is: permissionless farms (open, deposit, harvest, claim, withdraw, EmergencyExit).

Lean 4 theorems: rewards solvency, stake solvency, guaranteed exit, immutable parameters, no overflow, safe Token-2022 filter.

Code and proofs: https://github.com/Aethel369/solana-yield-farm-lean

**3/7**
Mainnet program: Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk
· upgrade authority: none
· reproducible binary (SHA-256 00291c9e…a7185)

Nobody can change it: no admin, no pause.

**4/7**
External verification: 3 formal bounties on Lean Proofs, resolved and paid on 17 Dec (0.19 SOL each to an independent prover).

⚠️ The proofs are about the published Lean MODEL, not the compiled bytecode. There has been no traditional external audit.

**5/7**
Fair Launch (terms frozen on-chain):
· $YL token, Token-2022, 1e9 supply, mint and freeze authority revoked
· 20–50 SOL, 1 SOL limit per wallet, first-come
· 51.282% buyers / 48.718% pool, 5% fee
· Lean AMM v2 pool, LP locked permanently
· Opening FDV 39–97.5 SOL

**6/7**
Before participating:
· AMM v2 upgradeable; token and presale immutable
· 1 SOL cap does not prevent sybil (≥20 wallets for soft cap, ≥50 for hard)
· Farm NOT live yet: the raise goes to the AMM pool, not a reward vault
· No promised yield; price is not covered by the proofs

**7/7**
Presale: https://leanclient.app/presales/8bKcCjL4S8zQpHa1m4neYUEQjdKtPtw8wrtFAGr7zD2B
Proofs: https://proofs.leanclient.app/launch/8bKcCjL4S8zQpHa1m4neYUEQjdKtPtw8wrtFAGr7zD2B/mainnet
Web: https://aethel369.github.io/solana-yield-farm-lean/

Finalize: 28 Dec, from the same browser/device and wallet as the Announce, without clearing browser data.

leanfarm.xyz is being configured.

---

## Notas de publicación

* Fijar (pin) el tweet 1/7 en el perfil y añadir en la bio el enlace a la web.
* Respuestas: no prometer rendimiento ni precio; remitir a la web y a `FAIR_LAUNCH.md`.
* En el tweet 4/7, incluir los enlaces a los 3 bounties si se publica como respuesta:
  https://leanclient.app/bounties/7QgEKEsba5VN1GL3qPWdMFFaSJDm13GG45t8fDzSmhCF,
  https://leanclient.app/bounties/dnYd4XGUKc41iEzFHoykBndcWpqBJS8MBFZp9wpitDy,
  https://leanclient.app/bounties/BgzLfjrfXbDTMywpScNDXatLGgzTJ7SukL4cArUP2LRd
* Cuando el DNS de leanfarm.xyz esté listo: añadir `site/CNAME`, custom domain en Pages y fijar un
  tweet de actualización con la nueva URL.
