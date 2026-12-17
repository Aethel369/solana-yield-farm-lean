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

## Notas de seguridad

- Ningún keypair se imprimió ni se commiteó. `keys/` está en `.gitignore`.
- `logs/finalize-mainnet.log` conserva el error transitorio con la frase semilla del buffer
  efímero redactada; esa cuenta ya no existe y no tiene lamports.
- `AUDIT_CLEARED` sigue siendo local (no commiteado).
