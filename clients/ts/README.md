# Cliente TypeScript para YieldFarm

Cliente mínimo con `@solana/web3.js` y `@solana/spl-token` para abrir una granja, depositar,
cosechar, reclamar, retirar y salir por emergencia contra el programa desplegado (devnet por
defecto). Incluye un comando `demo` que ejecuta el ciclo completo con mints y cuentas nuevas.

## Requisitos

- Node.js 18+ (probado con Node 22) y npm.
- Una billetera con SOL en el clúster (para rent y fees). Por defecto se usa
  `~/.config/solana/id.json`; puedes indicar otra con `KEYPAIR`.
- `RPC_URL` (por defecto `https://api.devnet.solana.com`) y `PROGRAM_ID` (por defecto
  `GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi`, el programa de devnet) son opcionales.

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
`amount = 0`, `rewards = 499 999` (recompensas liquidadas por el `Withdraw` que el
`EmergencyExit` no toca; un `claim` posterior las paga).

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
src/index.ts    cliente CLI (demo, show, open, deposit, withdraw, claim, exit, harvest)
dist/           compilado (npm run build)
```
