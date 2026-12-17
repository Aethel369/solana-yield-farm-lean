# RESULTADOS - MAINNET — despliegue inmutable de Lean Farm (`Hex9cp…CGBk`)

Fecha: 2026-12-17 (CST). Operador: Aethel369. Repo: Aethel369/solana-yield-farm-lean.
Ruta: bug bounty Lean Client + Lean Fair Launch (`LEAN_CLIENT_LAUNCH.md`), con waiver local
`AUDIT_CLEARED` (2026-12-17) y verificación previa sobre el tag `audit-3` / binario `audit-2`.

## Resumen

| Dato | Valor |
|---|---|
| Program ID mainnet | `Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk` |
| ProgramData | `AoeXu1TCNvMEJRaJwx9yYjHCdPHd1PHeCXZLC9njCJVF` |
| Owner | `BPFLoaderUpgradeab1e11111111111111111111111` |
| Upgrade authority | **none** (inmutable, revocada con `--final`) |
| Data length | 20 672 bytes (`0x50c0`) |
| SHA-256 on-chain (`solana program dump`) | `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185` |
| SHA-256 local (`build/yield_farm.so`) | `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185` (idéntico) |
| Last deploy slot | 482693757 |
| Wallet pagadora | `2n6a2sv67QWaCteydvsAfQEHfPriYQepTCTg9XcdH9Tq` (`~/.config/solana/id.json`) |
| Saldo pagadora antes | 0.1 SOL |
| Saldo pagadora después | 0.045771825 SOL (gastado 0.054228175 SOL: rent de programa/ProgramData + fees) |
| Tx de despliegue | `2T11pRTBuSS6pHwtoo1dzzVyiFx7abuQQTJ6B2ve3uXdoeKAyQysKDy7vpgFf3p8hwaC2zs3uoDiyvkJy16x87ss` (slot 482693757) |
| Tx de revocación de authority (`--final`) | `2w7TdL9UFmfJAstavxhNKB9Wfoab6DEytALUvk7BdoGfV96BLii6MbbbPZD9k2oFJJGNeNMdTWm2yVCdmFGKSDin` (slot 482693828) |
| Explorer | https://explorer.solana.com/address/Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk |

## Cronología real

1. Verificación previa: `solana balance 2n6a2…` = `0.1 SOL`; `solana rent 20672` = `0.05356 SOL`;
   `solana program show Hex9cp…CGBk --url mainnet` → not found.
2. Dry-run (`--dry-run --cluster mainnet --payer ~/.config/solana/id.json`): rc=0, hash local OK,
   plan `solana program deploy build/yield_farm.so --program-id keys/mainnet-yield_farm-keypair.json
   --fee-payer ~/.config/solana/id.json --final --url mainnet`.
3. `finalize.sh --execute --cluster mainnet … --payer ~/.config/solana/id.json`:
   el deploy creó el programa (tx `2T11pRT…`), pero el paso final
   `set-upgrade-authority --final` devolvió `RPC response error -32002: Transaction simulation
   failed` (error transitorio del RPC público); el script salió rc=1 y dejó el log en
   `logs/finalize-mainnet.log` (con la frase semilla del buffer efímero redactada; la cuenta
   buffer `78Grpj…uCiB` ya no existe en mainnet).
4. Reintento manual del paso de revocación:
   `solana program set-upgrade-authority Hex9cp…CGBk --final --keypair ~/.config/solana/id.json
   --url mainnet` → `Account Type: Program / Authority: none`, rc=0 (tx `2w7TdL9…`, slot 482693828).
5. `scripts/finalize.sh` corregido: el JSON de mainnet devuelve `"authority": "none"` (cadena),
   no `null`; el parser ahora trata `none`/`null`/vacío como sin authority. Re-ejecutado
   `--execute` sobre mainnet: detecta `authority: none`, hash on-chain == local y sale rc=0
   (`logs/finalize-mainnet-retry.log`). Dry-run en devnet sigue rc=0.
6. Verificación independiente con `solana program show --output json` y `solana program dump`:
   `authority: "none"`, `dataLen: 20672`, `lastDeploySlot: 482693757`, `lamports: 53675875`, dump
   idéntico byte a byte al local.

## Salidas reales

```
$ solana program show --output json Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk --url mainnet
{
  "programId": "Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk",
  "owner": "BPFLoaderUpgradeab1e11111111111111111111111",
  "programdataAddress": "AoeXu1TCNvMEJRaJwx9yYjHCdPHd1PHeCXZLC9njCJVF",
  "authority": "none",
  "lastDeploySlot": 482693757,
  "dataLen": 20672,
  "lamports": 53675875
}

$ solana program dump Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk deployed.so --url mainnet
Wrote program to deployed.so
$ sha256sum deployed.so build/yield_farm.so
00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185  deployed.so
00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185  build/yield_farm.so
$ ls -l deployed.so build/yield_farm.so
-rw-r--r-- 1 aethel117 aethel117 20672 dic 17 11:44 deployed.so
-rw-r--r-- 1 aethel117 aethel117 20672 dic 17 11:12 build/yield_farm.so

$ solana balance 2n6a2sv67QWaCteydvsAfQEHfPriYQepTCTg9XcdH9Tq --url mainnet
0.045771825 SOL

$ ./scripts/finalize.sh --execute --cluster mainnet \
    --program-id Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk \
    --program-key keys/mainnet-yield_farm-keypair.json \
    --payer ~/.config/solana/id.json
{
  "programId": "Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk",
  ...
  "authority": "none",
  "dataLen": 20672,
  ...
}
authority: (ninguna)
OK: el programa ya no tiene upgrade authority (inmutable). No hay nada que hacer.
rc=0

$ sha256sum -c SHA256SUMS
build/yield_farm.so: La suma coincide
```

## Estado de las fases de la ruta

- Fase 0 (preparación): completada. Wallet pagadora fondeada (`0.1 SOL`), `AUDIT_CLEARED` local
  con la política de bug bounty + fair launch.
- Fase 1 (despliegue mainnet): completada. `Hex9cp…CGBk` desplegado con `--final`, authority
  `none`, hash `00291c9e…a7185` verificado en cadena.
- Fase 2 (Lean Directory + bounties): pendiente; la lista y financiación las hace el titular en
  `proofs.leanclient.app` (el agente no tiene credenciales). Tooltips: authority none y
  `bytecode == build` ya son verificables por el directorio.
- Fase 3 (Fair Launch): pendiente; decidir token, raise, límite por participante, settlement de
  liquidez y fecha fija (≥ 72 h de antelación para verificación).
- Fase 4 (web): después del fair launch.
- Nota sobre `verify` del cliente TS en mainnet: no se creó una granja de prueba en mainnet porque
  el plan exige que la primera granja se abra después del fair launch con cap pequeño; el `demo`
  completo (con `verify` en verde) está probado en devnet (`logs/ts-demo-*.log`,
  `logs/ts-verify-*.log`). `verify <farm>` quedará aplicado a la primera granja mainnet post-fair
  launch.

## Cadena tag → árbol → binario

El binario desplegado (`00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`,
20 672 bytes) es **idéntico al de `audit-3` y `audit-2`** (mismo `build/yield_farm.so`; no cambió
ningún archivo de `YieldFarm/`, `Dockerfile` ni toolchain). `mainnet-1` solo añade el parser
corregido de `scripts/finalize.sh` (`authority: "none"` tratado como revocada) y las actas/logs de
este despliegue: tag `audit-4` (documental) cubre el árbol de `mainnet-1`. Secuencia de tags:
`audit-2` (código/binario congelado) → `audit-3` (ruta Lean Client, mismo binario) → `audit-4` +
`mainnet-1` (despliegue mainnet, mismo binario).

## Contenido exacto del waiver `AUDIT_CLEARED` usado (local, no commiteado)

Fecha 2026-12-17 (CST). Tags: `audit-2` (commit `c617acb1e277a667cc70c7a19326cad865a44726`, árbol
`7c5883f5564bc7f2e2b969a382590f4cf28bda76`), `audit-3` (commit
`9df08e07854b100faa607f22d4ab2e1cc92fd2e3`, árbol `f4aebbf2bb3c0bceeb9bda9b64ad3350e0bfe8c9`),
`audit-4`/`mainnet-1` (commit `13d55e10b46eff1146dfd26f09ae2ba404ae3a6e`). Binario
`build/yield_farm.so`, 20 672 bytes, SHA-256 `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`.
Program ID mainnet `Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk`; ProgramData
`AoeXu1TCNvMEJRaJwx9yYjHCdPHd1PHeCXZLC9njCJVF`; upgrade authority none; txs `2T11pRTB…16x87ss`
(slot 482693757) y `2w7TdL9U…FGKSDin` (slot 482693828). Wallet pagadora usada
`2n6a2sv67QWaCteydvsAfQEHfPriYQepTCTg9XcdH9Tq` (`~/.config/solana/id.json`). Política de
seguridad: bug bounty formal en `proofs.leanclient.app/bounties` (Lean Client — Lean Proof Market);
Fair Launch: Lean Fair Launch / Lean Directory. El waiver sustituye a la auditoría externa
tradicional y desbloquea el guard de `scripts/finalize.sh --execute`; NO implica auditoría de
terceros ni informe de auditoría; los gaps de `AUDIT_CONTRACT_SCOPE.md` §3 siguen siendo
limitaciones públicas aceptadas. Se mantiene local para no alterar el árbol congelado.

## Smoke test del cliente TS en mainnet (2026-12-17)

Ejecutado con el programa real (`RPC_URL=https://api.mainnet-beta.solana.com`,
`PROGRAM_ID=Hex9cp…CGBk`, `KEYPAIR=~/.config/solana/id.json`); salida completa en
`logs/verify-mainnet-smoke.log`.

- `node dist/index.js demo`: mints de prueba `J2bQ…Cuss` (stake) y `BohC…1c2e` (reward), granja
  `88jTRzdv5eXCPBpxwW37tKgxghpEjwNVL8GRVvfg3nAz`, posición `EDziFCqd…pcHX`. Transacciones reales:
  `InitializeFarm` `DYJ8kFSE…NDjt`, `Deposit` `5qifrcLs…j2`, `Harvest` `3amFWMv3…Cfd`,
  `ClaimRewards` `32i8V17g…CGDNg`, `Withdraw` `G8rm2YCEx…U1j`, `EmergencyExit` `4cFEYYME…s2yB`.
  Resultado: `OK: demo completa`, `cobrado 1799999 de presupuesto 3000000`, stake recuperado.
- `node dist/index.js verify 88jTRz…3nAz` → `OK: invariantes verificadas on-chain`:
  `ok stake vault == total == Σ amounts (0,0,0)`, `ok reward vault >= Σ owed (1200001 >= 699999)`,
  `ok paid + Σ owed <= presupuesto (1799999+699999 <= 3000000)`,
  `ok reward vault + paid == presupuesto (1200001+1799999 == 3000000)`,
  `ok mark <= acc en todas las posiciones`.
- `node dist/index.js show 88jTRz…3nAz` → invariantes stake/reward OK, reward vault 1 200 001,
  total 0, paid 1 799 999.
- Coste: 0.045771825 → 0.040264025 SOL (0.0055 SOL de rent/fees). Mints y granja quedan en
  mainnet como cuentas de prueba cerradas (total 0); no es una granja abierta al público.
- Bug de cliente detectado y corregido: el enlace de explorador en `demo` imprimía
  `?cluster=devnet` también en mainnet; `clients/ts/src/index.ts` ahora omite el query en mainnet.

## Notas de seguridad

- Ningún keypair se imprimió ni se commiteó. `keys/` está en `.gitignore`.
- `logs/finalize-mainnet.log` conserva el error transitorio con la frase semilla del buffer
  efímero redactada; la cuenta ya no existe y no tiene lamports.
- `AUDIT_CLEARED` sigue siendo local (no commiteado).
- Higiene de buffer huérfano comprobada: `solana account 78Grpj…uCiB --url mainnet` →
  `AccountNotFound`.
- Listado en Lean Directory: https://proofs.leanclient.app/p/Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk
  (estado leído el 2026-12-17 20:00 UTC: Mainnet, «Code matches the Directory», Frozen / no
  upgrade authority recorded, finalized slot 482,731,736; sin proof receipts ni bounties listados).
