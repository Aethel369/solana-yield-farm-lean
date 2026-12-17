# AUDIT_CONTACT_LOG — registro de envío y respuesta del paquete de verificación externa

Este registro documenta el estado del contacto/verificación externa. Lo mantiene el titular del
proyecto. El agente que prepara el repositorio no tiene buzón de correo ni credenciales para
enviar el paquete por su cuenta; por eso las filas dicen **no enviado** y no se inventa ninguna
fecha de envío/respuesta.

**Cambio de ruta (2026-12-17):** la auditoría externa tradicional se sustituye por el bug bounty
formal en Lean Client (https://proofs.leanclient.app/bounties) + Lean Fair Launch
(https://proofs.leanclient.app). Ver `LEAN_CLIENT_LAUNCH.md`. El paquete de `audit-2` no se envió
a ningún auditor; la siguiente tabla registra el estado con la ruta nueva.

| Fecha (UTC/CST) | Destinatario | Paquete enviado | Estado / respuesta |
|---|---|---|---|
| 2026-12-16 | (pendiente de elegir: p. ej. OtterSec) | `AUDIT_PACKAGE.md` + `AUDIT_CONTRACT_SCOPE.md` del tag firmado `audit-2` (commit/tree en el mensaje del tag; binario 20 672 bytes SHA-256 `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`) | **Preparado, NO enviado.** Ruta abandonada el 2026-12-17 por decisión del titular (se pasa a bug bounty Lean Client + fair launch). |
| 2026-12-17 | Lean Client — Lean Proof Market (mainnet), programa `Hex9cp…CGBk` | 3 bounties SOL canónicos de 0.20 SOL (solvencia de recompensas, solvencia de stake, salida garantizada) con preflight `ok` | **Publicados y visibles:** `available: 3` en `list_bounties`. Vaults: `7QgEKEsba5VN1GL3qPWdMFFaSJDm13GG45t8fDzSmhCF`, `dnYd4XGUKc41iEzFHoykBndcWpqBJS8MBFZp9wpitDy`, `BgzLfjrfXbDTMywpScNDXatLGgzTJ7SukL4cArUP2LRd`; páginas `https://leanclient.app/bounties/<vault>`. Vencimiento 2027-01-16; refund tras gracia ~2027-01-23. Txs/statement hashes en `bounties/README.md` y `logs/bounty-statements.log`. Un intento previo con vaults no canónicos se canceló y recuperó (sponsorSigns, sin submissions). Sponsor 2n6a2…cdH9Tq: 0.790264 → 0.177843 SOL. |
| 2026-12-17 | Lean Client — Lean Directory / bounties (`proofs.leanclient.app`) | Listado del programa `Hex9cp…CGBk` y bounty de las propiedades de `LEAN_CLIENT_LAUNCH.md` Fase 2 | **Listado hecho:** https://proofs.leanclient.app/p/Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk (Mainnet, «Code matches the Directory», Frozen sin upgrade authority, finalized slot 482,731,736). Listado y MCP Lean (`leanclient`, 8 tools) verificados; `check_eligibility(2n6a2…cdH9Tq)` → `eligible: true`, `posting_enabled: true`. |

## Qué incluir al listar el programa y abrir el bounty

* Repo y tag firmado `audit-2`: `git verify-tag audit-2` (clave `24E8C29A7E978F0EA73CF72DA346CE966D59115D`,
  huella pública en `gh gpg-key list`; el mensaje firmado del tag incluye commit, árbol, tar/tgz y
  hash del binario). Tag documental `audit-3` sobre el mismo binario para la ruta Lean Client.
* Program ID mainnet `Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk`, binario 20 672 bytes SHA-256
  `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`, sin upgrade authority.
* `AUDIT_PACKAGE.md` (evidencia: binario/hash, comandos, teoremas y axiomas, gaps, 18 vectores,
  decisión whitelist) y `AUDIT_CONTRACT_SCOPE.md` (propiedades a financiar, qué paga el bounty,
  gaps públicos aceptados, criterio de cierre 4.1, fuera de alcance).
* Propiedades del bounty: `reach_solvent_rewards`, `reach_solvent_stake`, `params_immutable`,
  `exit_always_succeeds`/`exit_pays_stake`, `mintExts_reads_exactly_tlv`,
  `reach_acc_two_words`/`reach_owed_le_rewardVault`.
* Aclaración: el bounty Lean Client paga proofs formales, no bugs de integración/económicos/CPI;
  para esos, canal de reporte tradicional y `THREAT_MODEL.md`.

## Qué registrar cuando haya respuesta o proof aceptado

1. Fecha y URL del listado en el Lean Directory; estado de `upgrade authority`/`bytecode == build`.
2. Bounties financiados (propiedad, monto, moneda, tx/vault) y proofs aceptados por el checker.
3. Hallazgos de integración/económicos por el canal de reporte y su estado.
4. Si un hallazgo exige cambio de código: nuevo commit, nuevo tag con su `reproduce.sh --long` y
   nuevo binario; no reutilizar los tags anteriores para el binario corregido.
5. Tras el fair launch: términos anunciados, fecha de apertura/cierre, settlement de liquidez y
   primera revisión pública a D0+N+7.
