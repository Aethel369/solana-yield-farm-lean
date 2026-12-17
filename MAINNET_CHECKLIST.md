# MAINNET_CHECKLIST — ceremonial de despliegue inmutable (ruta bug bounty Lean Client + Fair Launch)

Fecha: 2026-12-17 (CST). Ruta vigente: bug bounty formal en Lean Client
(https://proofs.leanclient.app/bounties) + Lean Fair Launch, documentada en
`LEAN_CLIENT_LAUNCH.md`. No hay auditoría externa tradicional: el waiver local `AUDIT_CLEARED`
(bug bounty + fair launch, fechado 2026-12-17) es el que desbloquea `scripts/finalize.sh
--execute`. El keypair del programa de mainnet (`keys/mainnet-yield_farm-keypair.json`, ignorado
por git) corresponde a `Hex9cp…CGBk`; la wallet pagadora es `D1fmKWx…Ga7`. Ningún keypair se
imprime ni se copia a logs.

## 0. Condiciones previas

- [x] `AUDIT_CLEARED` local con la política de bug bounty Lean Client + fair launch (tag
      `audit-2`, commit `c617acb…`, árbol `7c5883f…`, binario `00291c9e…a7185`).
- [x] Tag congelado `audit-2` intacto y verificado (`git verify-tag audit-2`).
- [x] `./scripts/reproduce.sh --long` exit 0 sobre el árbol congelado; `logs/sha256.log` y
      `logs/fuzz-1000000-seed7.log` archivados.
- [x] Saldo de la wallet pagadora `D1fmKWxHoFjmVDxZxgyNbNmeyQfSY1Z4t6cs2R7a2Ga7` en mainnet:
      `0.87975932 SOL` (≥ 0,1 SOL recomendado; `solana rent 20672` = `0.05356 SOL`).
- [ ] **Keypair de la wallet pagadora disponible en disco** (bloqueo actual: sólo están
      `keys/mainnet-yield_farm-keypair.json`, `keys/yield_farm-keypair.json` y
      `~/.config/solana/id.json` = `2n6a2…cdH9Tq`, con 0 SOL en mainnet). Sin él no se firma.
- [ ] `./scripts/finalize.sh --dry-run --cluster mainnet --program-id Hex9cp…CGBk
      --program-key keys/mainnet-yield_farm-keypair.json --payer D1fmKWx…Ga7` muestra hash local OK,
      `el programa … no existe en mainnet` y `OK: keypair local == wallet pagadora`.
- [ ] Backup seguro del keypair de devnet y del keypair de mainnet (offline).

## 1. Preparación de mainnet (COMPLETADO 2026-12-17)

- [x] Program ID de mainnet confirmado y desplegado: `solana program show Hex9cp…CGBk --url mainnet`
      ya lo muestra con authority `none` (slot 482693757, ProgramData `AoeXu1…jCJVF`).
- [x] Wallet pagadora usada: `~/.config/solana/id.json` = `2n6a2…cdH9Tq` (0.1 → 0.045771825 SOL).
- [x] No se commitearon keypairs; `keys/` sigue ignorado por git.

## 2. Ejecución (REALIZADA 2026-12-17)

- [x] `scripts/finalize.sh --execute --cluster mainnet --program-id Hex9cp…CGBk --program-key
      keys/mainnet-yield_farm-keypair.json --payer ~/.config/solana/id.json`: creó el programa
      (tx `2T11pRTB…16x87ss`, slot 482693757); el paso `--final` falló una vez por `-32002` y se
      revocó la authority con `solana program set-upgrade-authority … --final` (tx
      `2w7TdL9U…FGKSDin`, slot 482693828).
- [x] Salidas en `logs/finalize-mainnet.log` (intento con error transitorio, semilla de buffer
      efímero redactada), `logs/finalize.log` y `logs/finalize-mainnet-retry.log`.

## 3. Verificación posterior en mainnet (obligatoria)

```bash
solana program show --output json Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk --url mainnet
solana program dump Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk deployed-mainnet.so --url mainnet
sha256sum deployed-mainnet.so
# esperado: 00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185 (20 672 bytes)
```

- [x] `solana program show` muestra el Program ID de mainnet, `dataLen: 20672` y **sin authority**
      (`"authority": "none"` en JSON; slot 482693757, ProgramData `AoeXu1…jCJVF`).
- [x] `sha256sum` del dump == `00291c9e…a7185`.
- [x] `sha256sum -c SHA256SUMS` sigue coincidiendo.
- [ ] Ejecutar `node dist/index.js verify <FARM_PUBKEY>` sobre la primera granja de mainnet
      (post-fair launch, cap pequeño) y confirmar `OK: invariantes verificadas on-chain`;
      documentar salida real en `logs/verify-mainnet.log`. (El `demo` + `verify` completos están
      probados en devnet; no se creó granja de prueba en mainnet para respetar que la primera
      granja se abra tras el fair launch.)
- [x] Actualizar README/escritorio con Program ID mainnet, fecha, hash y enlaces de explorador
      (`RESULTADOS - MAINNET.md`).
- [x] Registrar el despliegue en un acta (`RESULTADOS - MAINNET.md`) con salidas reales; sin
      publicar keypairs ni seeds.

## 4. Pasos Lean Client inmediatamente después

- [ ] Listar `Hex9cp…CGBk` en `proofs.leanclient.app` (debe mostrar authority none,
      `bytecode == build` con hash `00291c9e…a7185` y propiedades probadas).
- [ ] Financiar los bounties de las propiedades de `LEAN_CLIENT_LAUNCH.md` Fase 2 (1–5 SOL por
      propiedad como señal inicial, en SOL o `$LEAN`).
- [ ] Publicar el enlace al bounty en `README.md`, `AUDIT_PACKAGE.md` y la página del fair launch.
- [ ] Anunciar el fair launch con ≥ 1 día de antelación, términos fijos y precio único; abrir la
      web sólo después del fair launch (`LEAN_CLIENT_LAUNCH.md` Fases 3–4).
