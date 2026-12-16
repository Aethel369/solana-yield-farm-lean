# MAINNET_CHECKLIST — ceremonial de despliegue inmutable (sólo tras auditoría)

Fecha: 2026-12-16. **No ejecutar nada de este documento hasta que la auditoría externa cierre**
y el auditor dé go. Hasta entonces el único comando de finalización permitido es
`./scripts/finalize.sh --dry-run`. El keypair del programa (`keys/yield_farm-keypair.json`,
ignorado por git) es la authority de upgrade de devnet; no se imprime ni se copia a logs.

## 0. Condiciones previas

- [ ] Auditoría externa cerrada con go y gaps aceptados por escrito (`AUDIT_CONTRACT_SCOPE.md` §3).
- [ ] Re-auditoría hecha si se tocó cualquier archivo de `YieldFarm/`, `Dockerfile` o toolchain.
- [ ] Tag congelado `audit-2` intacto y verificado (`git describe --tags --exact-match` = `audit-2`).
- [ ] `./scripts/reproduce.sh --long` exit 0 sobre el tag congelado; `logs/sha256.log` y
      `logs/fuzz-1000000-seed7.log` archivados.
- [ ] `./scripts/finalize.sh --dry-run` muestra `OK: hash desplegado == hash local` y
      `OK: firmante == authority` (en devnet).
- [ ] Backup seguro del keypair de devnet (offline) y **keypair nuevo para mainnet** generado
      sin exponerlo en shell ni en logs; verificar `solana address` coincide con la authority
      esperada antes de firmar.

## 1. Preparación de mainnet-beta

- [ ] Configurar CLI en mainnet-beta (`solana config set --url https://api.mainnet-beta.solana.com`).
- [ ] Comprobar saldo del firmante/payer para rent + deployment (~0,05–0,1 SOL; confirmar con
      `solana rent 0` / tamaño real de ProgramData).
- [ ] Confirmar Program ID nuevo de mainnet y que no existe ya:
      `solana program show <PROGRAM_ID> --url mainnet-beta` debe fallar con not found.
- [ ] Registrar en un archivo local fuera del repo: Program ID, keypair path, authority pubkey,
      fecha y operador. No commitear keypairs.

## 2. Ejecución (sólo con go de auditoría)

- [ ] `./scripts/finalize.sh --execute` (por defecto exige hash local == hash desplegado en devnet,
      firmante == authority y muestra el comando `--final`; revisar `scripts/finalize.sh` antes).
- [ ] Con `--final`, comprobar que el program ID de salida es el nuevo de mainnet y que la
      authority de upgrade se revoca/queda nula según diseño (sin autoridad que pueda cambiar el
      programa).
- [ ] Guardar la salida real de la transacción en `logs/finalize-mainnet.log`.

## 3. Verificación posterior en mainnet (obligatoria)

```bash
solana program show --output json <PROGRAM_ID> --url mainnet-beta
solana program dump <PROGRAM_ID> /tmp/deployed-mainnet.so --url mainnet-beta
sha256sum /tmp/deployed-mainnet.so
# esperado: 00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185
```

- [ ] `solana program show` muestra el Program ID de mainnet y **sin authority** (immutable).
- [ ] `sha256sum` del dump == `00291c9e…a7185` (20 672 bytes).
- [ ] `sha256sum -c SHA256SUMS` en el tag `audit-2` sigue coincidiendo.
- [ ] Ejecutar `node dist/index.js verify <FARM_PUBKEY>` sobre una granja de mainnet de prueba
      (o `show`) y confirmar `OK: invariantes verificadas on-chain` si se crea una granja;
      documentar salida real en `logs/verify-mainnet.log`.
- [ ] Actualizar README/escritorio con Program ID mainnet, fecha, hash y enlaces de explorador.
- [ ] Registrar el despliegue en un acta (`RESULTADOS - MAINNET …md`) con salidas reales; no
      publicar keypairs ni seeds.
