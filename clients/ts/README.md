# Cliente TypeScript para YieldFarm

Cliente mínimo con `@solana/web3.js` y `@solana/spl-token` para abrir una granja, depositar,
cosechar, reclamar, retirar y salir por emergencia contra el programa desplegado (devnet por
defecto). Incluye un comando `demo` que ejecuta el ciclo completo con mints y cuentas nuevas.

## Requisitos

- Node.js 18+ (probado con Node 22) y npm.
- Una billetera con SOL en el clúster (para rent y fees). Por defecto se usa
  `~/.config/solana/id.json`; puedes indicar otra con `KEYPAIR`.
- `RPC_URL` (por defecto `https://api.devnet.solana.com`), `PROGRAM_ID` (por defecto
  `GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi`, el programa de devnet) y `CLUSTER` son opcionales.
  En mainnet: `RPC_URL=https://api.mainnet-beta.solana.com
  PROGRAM_ID=Hex9cpYwiLWrqYVaGmGvEMVRzRNgSMkAzwCj5LAFCGBk` (smoke test real en
  `logs/verify-mainnet-smoke.log`; los enlaces de explorador omiten `cluster=devnet` en mainnet).

```sh
cd clients/ts
npm install
npm run build
export KEYPAIR="$HOME/.config/solana/id.json"
node dist/index.js demo
```

No uses claves de mainnet en devnet ni subas keypairs al repositorio. El `demo` crea mints y
granjas nuevas (no toca granjas existentes) y gasta unos pocos miles de lamports en rent.

## `demo`: ciclo completo en devnet

`demo` crea dos mints SPL (stake y reward), acuña 1 000 000 al usuario y el presupuesto
`rate·(stop−start) = 100 000·30 = 3 000 000` en su cuenta de recompensas, abre una granja con
`start = slot_actual + 60` y ejecuta en orden:

1. `InitializeFarm(0)` — crea la granja (152 bytes) y transfiere el presupuesto al reward vault.
2. `Deposit(1)` — crea la cuenta posición (104 bytes) y mete 1 000 000 en stake.
3. `Harvest(3)` — avanza el calendario (una sola cuenta, permisionless) tras esperar a que el
   slot supere `start + 4`.
4. `ClaimRewards(4)` — cobra lo acumulado (comprueba que lo cobrado == `paid` de la granja).
5. `Withdraw(2)` — retira 400 000 (parcial), conservando lo ya liquidado.
6. `EmergencyExit(5)` — devuelve los 600 000 restantes sin tocar la contabilidad de recompensas.

Al final verifica: `total == 0`, el usuario recupera su stake íntegro, `stake vault == 0`,
`reward vault + paid == presupuesto`. Salida real de una ejecución en devnet
(`logs/ts-demo-devnet.log` del repo):

```
[0] InitializeFarm Rp1YzVqs... https://explorer.solana.com/tx/Rp1YzVqs...?cluster=devnet
    farm 8DxPBGTyMmfMqesDiVNZ8nJSLLA1nQs8aN1aGzkS9bw4 presupuesto 3000000
[1] Deposit 21mtqjdy... https://explorer.solana.com/tx/21mtqjdy...?cluster=devnet
    total 1000000 stake vault 1000000
    slot de cosecha 533417233 (stop 533417257)
[3] Harvest 5TKNqFRq... https://explorer.solana.com/tx/5TKNqFRq...?cluster=devnet
    last 533417237 accW 1 accF 0
[4] ClaimRewards 3961ycad... https://explorer.solana.com/tx/3961ycad...?cluster=devnet
    cobrado 1600000 paid 1600000
[2] Withdraw 4otxSk38... https://explorer.solana.com/tx/4otxSk38...?cluster=devnet parcial 400000
    total 600000
[5] EmergencyExit 5BBc1ase... https://explorer.solana.com/tx/5BBc1ase...?cluster=devnet
    total 0 stake del usuario 1000000
OK: demo completa
  farm      8DxPBGTyMmfMqesDiVNZ8nJSLLA1nQs8aN1aGzkS9bw4
  position  3RH3y9fiUJRT1WxFrg9EmB2pSbMD56dVaxvU5uMPAEAD
  cobrado   1600000 de presupuesto 3000000
```

`node dist/index.js show <farm> [--position <position>]` imprime el estado parseado de la
granja/posición, los saldos de los vaults y si las invariantes de stake y reward se cumplen.
En esa misma demo, tras la salida, `logs/ts-show-devnet.log` muestra `invariante stake OK`,
`invariante reward OK`, `reward vault = 1 400 000`, `paid = 1 600 000` y en la posición
`amount = 0`, `rewards = 499 999`.

Sobre estos dos valores que a veces sorprenden:

* **`accF` grande no es un error.** `acc` se guarda en punto fijo `1/S` con `S = 2^64−1` en dos
  palabras: `accW` (parte entera) y `accF` (fracción `0 ≤ accF < S`). En la demo `accF =
  1 844 674 407 370 955 161 ≈ S/10` es simplemente la parte fraccionaria canónica que produce
  `rate·Δt / total`; el teorema `reach_accF_lt` de `YieldFarm/Overflow.lean` garantiza que
  siempre queda por debajo de `S`.
* **`rewards = 499 999` tras `Withdraw`/`EmergencyExit` es correcto.** Las recompensas liquidadas
  por `Withdraw` quedan guardadas en la posición hasta que se llama a `ClaimRewards`; el
  `EmergencyExit` devuelve exactamente el stake (`exit_pays_stake`) y no toca las recompensas
  pendientes. Un `claim` posterior las paga aunque `amount` sea 0.

### `verify <farm>`: invariantes on-chain para todos los poseedores

`node dist/index.js verify <FARM_PUBKEY>` recorre **todas** las posiciones de la granja (vía
`getProgramAccounts` con filtros por `magic` y por `farm`), reconstruye en BigInt el acumulador
y lo debido a cada posición con el mismo modelo que `YieldFarm/Model.lean`, y comprueba:

1. `stake vault == total == Σ amounts`
2. `reward vault ≥ Σ owed`
3. `paid + Σ owed ≤ budget` (`budget = rate·(stop−start)`)
4. `reward vault + paid == budget`
5. `mark ≤ acc` en todas las posiciones

Salida real sobre la granja de la demo (`logs/ts-verify-devnet.log`):

```
verify granja 8DxPBGTyMmfMqesDiVNZ8nJSLLA1nQs8aN1aGzkS9bw4 — slot 533443337 — posiciones 1
acc alcanzado   accW 2 accF 1844674407370955161
ok   stake vault == total == Σ amounts (vault 0, total 0, Σ amounts 0)
ok   reward vault >= Σ owed (vault 1400000, Σ owed 499999)
ok   paid + Σ owed <= presupuesto (paid 1600000 + owed 499999 <= 3000000)
ok   reward vault + paid == presupuesto (1400000 + 1600000 == 3000000)
ok   mark <= acc en todas las posiciones (0 posiciones con mark > acc)
OK: invariantes verificadas on-chain
```

Si alguna invariante falla, imprime `FAIL` y termina con código de salida 1. Es útil para
usuarios y auditores: las propiedades del modelo son observables sobre la cadena sin confiar en
el cliente que las consulta.

## `demo-active` y `verify` con posiciones activas

`node dist/index.js demo-active` crea una granja nueva con dos posiciones activas (1 000 000 y
500 000 en stake), cosecha y reclama sólo la primera posición, dejando la segunda con
recompensas pendientes. Salida real en devnet (`logs/ts-demo-active-devnet.log`):

```
[0] InitializeFarm 33EFNPdd... presupuesto 4000000
[1] Deposit pos1 (1 000 000) TyDmXGhw...
[1] Deposit pos2 (500 000) 3h9Aga16...
    slot de cosecha 533475125 (stop 533475157)
[3] Harvest dTvCeQDG...
[4] ClaimRewards pos1 WVhuDwi7...
farm 7mj5X6veu4cYajMmS9B81eHvunY8YZSCfSNWrSR8Xygd
pos1 HMaaaVvLKpe5xwxLpDHicsgD4gGgDEnFpFSeR3Ded7Ar
pos2 5Zwda1T422B6VuJ7fNuWc2JM6SrtN26jDLyPCWMRsjyT
total 1500000 paid 1266666 reward cobrado pos1 1266666
OK: demo-active (2 posiciones activas, pos2 con recompensas pendientes)
```

`node dist/index.js verify <farm>` sobre esa granja (`logs/ts-verify-devnet-active.log`):

```
verify granja 7mj5X6veu4cYajMmS9B81eHvunY8YZSCfSNWrSR8Xygd — slot 533475215 — posiciones 2
acc alcanzado   accW 2 accF 12297829382473034410 (accF/S = 0.6667)
ok   stake vault == total == Σ amounts (vault 1500000, total 1500000, Σ amounts 1500000)
ok   reward vault >= Σ owed (vault 2733334, Σ owed 2733333)
ok   paid + Σ owed <= presupuesto (paid 1266666 + owed 2733333 <= 4000000)
ok   reward vault + paid == presupuesto (2733334 + 1266666 == 4000000)
ok   mark <= acc en todas las posiciones (0 posiciones con mark > acc)
OK: invariantes verificadas on-chain
```

## Comandos individuales (paso a paso)

La granja se identifica por la cuenta `farm` (clave pública) y cada usuario por su cuenta
`position`. Los keypairs de `farm` y `position` se guardan en archivos JSON (se crean si no
existen; en `open` el archivo debe contener una clave nueva para firmar la creación). Todos los
comandos firman con `KEYPAIR` como usuario/funder.

```sh
# 0) Prepara mints y cuentas de token (con spl-token CLI o tu script).
#    - stake mint y reward mint (6 decimales en el demo)
#    - la cuenta de reward del fundador debe tener el presupuesto
#      rate * (stop - start) antes de abrir la granja.

# 1) Abrir granja: start debe ser >= slot actual y stop > start; rate > 0.
#    Genera/guarda la clave de la granja en farms/mi-granja.json
node dist/index.js open \
  --farm-key farms/mi-granja.json \
  --stake-mint <STAKE_MINT> --reward-mint <REWARD_MINT> \
  --rate 100000 --start <SLOT_FUTURO> --stop <SLOT_FUTURO + 30>

# 2) Depositar: crea la cuenta posición si no existe y firma con ella.
node dist/index.js deposit \
  --farm <FARM_PUBKEY> --position-key positions/mi-pos.json \
  --stake-mint <STAKE_MINT> --amount 1000000

# 3) Cosechar (cualquiera, sin firmar; avanza last/acc)
node dist/index.js harvest --farm <FARM_PUBKEY>

# 4) Reclamar recompensas (el usuario firma; transfiere lo debido de reward vault a su cuenta)
node dist/index.js claim \
  --farm <FARM_PUBKEY> --position-key positions/mi-pos.json \
  --reward-mint <REWARD_MINT>

# 5) Retirar parcialmente o salir por emergencia
node dist/index.js withdraw \
  --farm <FARM_PUBKEY> --position-key positions/mi-pos.json \
  --stake-mint <STAKE_MINT> --amount 400000
node dist/index.js exit \
  --farm <FARM_PUBKEY> --position-key positions/mi-pos.json \
  --stake-mint <STAKE_MINT>

# Inspeccionar estado e invariantes
node dist/index.js show <FARM_PUBKEY> --position <POSITION_PUBKEY>
node dist/index.js verify <FARM_PUBKEY>    # todas las posiciones + invariantes on-chain
node dist/index.js demo-active             # granja con 2 posiciones activas (para probar verify)
```

### Reglas que impone el programa y conviene recordar

- `start` no puede estar en el pasado (`InitializeFarm` exige `now <= start < stop`); deja margen
  de slots entre la medición y el envío de la transacción. `stop <= start` o presupuesto 0
  devuelve `Custom(4)`.
- El presupuesto completo `rate·(stop−start)` se transfiere al reward vault al abrir; el
  fundador no puede retirarlo después.
- `Withdraw` con `amount > stake` devuelve `Custom(9)`; usa `exit` para recuperar todo el stake
  sin calcular recompensas.
- `EmergencyExit` devuelve el stake exacto y no toca `acc`, `last`, `paid` ni las recompensas
  liquidadas de la posición. Las recompensas ya liquidadas se pueden reclamar después con
  `claim`.
- Las recompensas liquidadas por `Withdraw` quedan en la posición (`rewards`) hasta que se
  llama a `ClaimRewards` (o `EmergencyExit` + `ClaimRewards`); no se pierden por retirar.
- Los vaults pertenecen a la autoridad PDA `find_program_address(["farm", farm], PROGRAM_ID)`.
  Sólo el programa firma por ella; el cliente nunca necesita esa clave.
- El programa en devnet es actualizable por su autoridad; no es inmutable hasta que se
  despliegue con `--final` (ver `AUDIT.md`).

## Codificación (referencia rápida)

- Instrucciones (primer byte): `0` InitializeFarm (datos: `0, bump, rate:u64, start:u64, stop:u64`,
  26 bytes), `1` Deposit (`1, amount:u64`, 9 bytes), `2` Withdraw (`2, amount:u64`),
  `3` Harvest (1 byte), `4` ClaimRewards (1 byte), `5` EmergencyExit (1 byte).
- Enteros `u64` little-endian.
- Cuentas: ver `src/index.ts` (`initIx`, `posIx`) o la tabla del `README.md` raíz.
- Layouts: farm 152 bytes y position 104 bytes (offsets documentados en `README.md`).

## Archivos

```
package.json, tsconfig.json
src/index.ts    cliente CLI (demo, show, verify, open, deposit, withdraw, claim, exit, harvest)
src/bs58.d.ts   tipos mínimos de bs58 (filtro getProgramAccounts)
dist/           compilado (npm run build)
```
