# Resultados — ronda: otosificación con `u64` del acumulador y verificación completa

Fecha de la ronda: 2026-12-15 (CST). Todo lo que sigue son salidas reales de esta máquina,
no descripciones.

## 1. Qué se añadió

* `YieldFarm/Overflow.lean` (nuevo, ~120 líneas): traduce las propiedades de contabilidad a
  cotas de 64 bits, usando `S = 2^64 − 1` como máximo de `u64`.
* `YieldFarm/Theorems.lean`: se añadió al invariante el campo

  ```lean
  hAcc : f.acc / S ≤ released f
  ```

  con la prueba de preservación en `inv_accrue` (caso `total = 1` y caso `total ≥ 2`, usando
  `div_add_le`, `fixed_point_div_S` y el lema `r / total + 1 ≤ r`). Es el campo que hace que
  la parte entera del acumulador (`accW`) nunca supere lo ya liberado, condición necesaria
  para que `checkedAdd64 accW (r/total)` del programa no desborde.

## 2. Compilación

```
$ lake build YieldFarm
✔ [76/76] Built YieldFarm.Overflow
✔ [74/76] Built YieldFarm
Build completed successfully (76 jobs).
```

```
$ lake env lean YieldFarm/Overflow.lean
(exit 0, sin errores ni warnings)
```

Sin `sorry` en ningún módulo:

```
$ grep -rc "sorry" YieldFarm/*.lean YieldFarm.lean | grep -v ":0"
(no resultados)
```

## 3. Axiomas (sólo los estándar de Lean)

```
$ lake env lean .lake/axioms.lean
'YieldFarm.Overflow.reach_acc_two_words' depends on axioms: [propext, Quot.sound]
'YieldFarm.Overflow.reach_accW_le' depends on axioms: [propext, Quot.sound]
'YieldFarm.Proofs.reach_inv' depends on axioms: [propext, Quot.sound]
'YieldFarm.Proofs.reach_rewards_bounded' depends on axioms: [propext, Quot.sound]
'YieldFarm.Proofs.inv_claim' depends on axioms: [propext, Quot.sound]
```

No se usó `Classical.choice` en estos cinco (el claim clásico lo usa otra parte del modelo),
ni ningún axioma adicional.

## 4. Teoremas de `YieldFarm/Overflow.lean`

| Teorema | Qué garantiza |
|---|---|
| `S_eq`, `S_lt_2pow64` | `S = 2^64 − 1`, o sea el escala es un `u64` |
| `reach_accW_le` | `acc / S ≤ released` en todo estado alcanzable |
| `reach_accW_lt` | si `budget ≤ U64Max`, entonces `acc / S ≤ U64Max` |
| `reach_accF_lt` | `acc % S < S` (la fracción es un `u64`) |
| `accrue_step_div` | lo que un `accrue` suma a `accW` es exactamente `r / total` |
| `accrue_frac_lt` | la fracción añadida es `< S` (y el producto intermedio cabe en 128 bits) |
| `accrue_accW_le` | `harvest` conserva `accW ≤ released` |
| `reach_owed_le_rewardVault` | `owed p ≤ rewardVault`: el `checkedSub` del claim nunca desborda |
| `reach_paid_le_budget` | `paid ≤ U64Max` si el presupuesto cabe |
| `reach_acc_two_words` | `acc < 2^64 · S`, el rango de las dos palabras del programa |
| `mark_le_acc` | `mark ≤ acc`: el `checkedSub acc − mark` siempre pasa |
| `reach_owed_le_budget` | `owed p ≤ U64Max` |
| `reach_total_le_stakeVault` | `total ≤ stakeVault` |

## 5. Pruebas LiteSVM (contra el `.so` y SPL Token real)

```
$ cd tests && STEPS=20000 ./target/release/yield-farm-tests
...
ok    random: la ejecución aleatoria coincide con el modelo tras cada paso (0 fallos en 20000 pasos)

69 ok, 0 fallos
```

Cobertura de la ejecución (salidas reales del binario, resumen): inicialización, depósito
(purchases de shares proporcionales), retirada con límite de stake (`Custom(9)` al retirar
más), rechazos de firmas, cuentas vault equivocadas (`Custom(1/2/3)`), instrucción desconocida
(`InvalidInstructionData`), harvest vacío, claim con `due == 1.000.000`, y la ejecución
aleatoria de 20 000 pasos con comparación paso a paso estado contra estado (cadena vs. modelo
Lean), incluyendo solvencia de stake y de recompensas y `paid + debido ≤ presupuesto`.

## 6. Binario

* `build/yield_farm.so`: 20 656 bytes, sBPF v3, 2 540 instrucciones.
* SHA-256: `7d0ea6d6c15e9e8b77d4f6710386617680b384a634e25d566b5866255842eb5f`
* Devnet: `GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi` (según README).

## 7. Qué NO se pudo verificar en esta máquina

* **Refinamiento bytecode ↔ fuente** (`Proof/yield_farm.lean` con `refine_auto` y `Spec.Auto`):
  no se completó porque construir `Spec.Auto` exige `LeanSVM.Compiler.Proofs`, que necesita más
  memoria de la disponible (7,2 GB; el build termina con *out of memory*). Los 69 tests
  LiteSVM sí ejecutan el `.so` real y validan su comportamiento; lo que falta es la igualdad
  formal byte a byte con el código fuente.
* **Auditoría independiente del binario** (OtterSec o similar): fuera de alcance aquí.

## 8. Próximos pasos sugeridos

1. Verificar el refinamiento en una máquina con ≥ 32 GB (o compilar `Spec.Auto` con menos
   paralelismo y `ulimit` mayor).
2. Desplegar en devnet y ejecutar la suite LiteSVM contra la cadena real (no solo el emulador).
3. Auditoría del binario y publicación del informe de la "Farm Safety Standard" (7 propiedades)
   contra los teoremas de `Theorems.lean`.


---

# Ronda: fuzzing estructurado, carrera de 1 000 000 de pasos y paquete de reproducibilidad

Fecha: 2026-12-15. Todo lo que sigue son salidas reales de esta máquina, no descripciones.

## 1. Qué se añadió

* `tests/src/main.rs`: el fuzz pasa a ser **estructurado** (`MODE=fuzz`, por defecto; `MODE=uniform`
  conserva la ejecución uniforme anterior).
  * 5 perfiles de granja simultáneos: `normal`, `largo` (rate 1, 2M slots), `presupuesto~u64::MAX`
    (`rate = 2^32−1`, `stop−start = 2^32−1`, presupuesto `(2^32−1)²`), `rate_alto_1_slot`
    (`rate = 10^12`, ventana de 1 slot) y `total_minimo_rate_max` (presupuesto casi `u64::MAX` con
    saldos diminutos: `total` como máximo 384).
  * Slots elegidos entre aristas: `now`, `now+1/+2/+10`, saltos aleatorios pequeños y grandes,
    `start−1`, `start`, `start+1`, `stop−1`, `stop`, `stop+1`, `last` de cada granja (sin retroceder).
  * Operaciones: depósito en posición nueva, depósito en posición existente, segunda posición para
    el mismo dueño, retiro, claim, salida de emergencia y harvest. Cantidades de retiro con aristas
    (`0, 1, 2, stake/2, stake±1, total, total+1, u64::MAX`, aleatorio); cantidades de depósito con
    aristas (`0, 1, 2, 3, 2^20, 2^40, 2^60, total±1, saldo/2, saldo`, aleatorio) acotadas por el saldo.
  * Tras cada paso: registro de la cadena == modelo, `stake vault == total == Σ amounts`,
    `reward vault ≥ Σ owed`, `paid + Σ owed ≤ budget`, `reward vault + paid == budget`, y la
    cadena acepta exactamente cuando el modelo acepta.
  * Resumen por perfil con operaciones aceptadas/total y picos de `accW`, `total` y `paid`.
* Prueba determinista de borde `edge_overflow_tests`: presupuesto `(2^32−1)²`, `total = 1`,
  `harvest` a mitad y `claim` al final; `acc = (0, presupuesto)`, se cobra el presupuesto exacto
  y el reward vault queda a 0.
* Paquete de reproducibilidad: `scripts/reproduce.sh`, `SHA256SUMS`, `logs/`, y objetivos
  `make reproduce` / `make reproduce-long`. `make clean` ahora sólo borra `build/`
  (`make distclean` borra también `tests/target`).
* `README.md` actualizado (pruebas, sección de reproducibilidad, estructura).

## 2. Pruebas LiteSVM (salida real)

```
$ ./scripts/reproduce.sh
...
ok    fuzz: la ejecución estructurada coincide con el modelo y las invariantes tras cada paso (0 fallos en 3000 pasos)

85 ok, 0 fallos
```

El recuento sube de 69 a 85 comprobaciones (16 de la prueba de borde `u64::MAX`; la antigua línea
`random` se sustituye por la salida de `fuzz`).

Carreras largas (`logs/fuzz-100000-seed1.log`, `logs/fuzz-100000-seed2.log`,
`logs/fuzz-1000000-seed7.log`):

```
$ RUSTC_WRAPPER= STEPS=100000 SEED=1 cargo run --release --manifest-path tests/Cargo.toml
  normal                 depósito 5790/5790  retiro 2311/4119  claim 3041/3041  salida 1175/1175  harvest 1762/1762  | pico accW 0 total 30000000 paid 0
  largo                  depósito 5739/5739  retiro 2157/3922  claim 3091/3091  salida 1193/1193  harvest 1803/1803  | pico accW 0 total 6597069766656 paid 0
  presupuesto~u64::MAX   depósito 5749/5749  retiro 2270/3949  claim 3074/3074  salida 1186/1186  harvest 1759/1759  | pico accW 4 total 6917529027641081856 paid 17013312779728772103
  rate_alto_1_slot       depósito 5823/5823  retiro 2350/4051  claim 2912/2912  salida 1226/1226  harvest 1677/1677  | pico accW 0 total 6755399441055744 paid 0
  total_minimo_rate_max  depósito 5733/5733  retiro 2215/4047  claim 3009/3009  salida 1265/1265  harvest 1793/1793  | pico accW 67575777085608241 total 384 paid 16516409775784184592
ok    fuzz: la ejecución estructurada coincide con el modelo y las invariantes tras cada paso (0 fallos en 100000 pasos)

85 ok, 0 fallos
```

```
$ RUSTC_WRAPPER= STEPS=100000 SEED=2 cargo run --release --manifest-path tests/Cargo.toml
...
ok    fuzz: la ejecución estructurada coincide con el modelo y las invariantes tras cada paso (0 fallos en 100000 pasos)

85 ok, 0 fallos
```

```
$ RUSTC_WRAPPER= STEPS=1000000 SEED=7 cargo run --release --manifest-path tests/Cargo.toml
  normal                 depósito 58147/58147  retiro 22310/39949  claim 29815/29815  salida 12205/12205  harvest 17957/17957  | pico accW 1003 total 30000000 paid 9999999
  largo                  depósito 57911/57911  retiro 22177/39640  claim 29947/29947  salida 12189/12189  harvest 17954/17954  | pico accW 0 total 6597069766656 paid 0
  presupuesto~u64::MAX   depósito 57326/57326  retiro 22401/39748  claim 30044/30044  salida 12131/12131  harvest 18204/18204  | pico accW 4 total 6917529027641081856 paid 16613993402875924094
  rate_alto_1_slot       depósito 58320/58320  retiro 22832/40557  claim 29959/29959  salida 12005/12005  harvest 18060/18060  | pico accW 0 total 6755399441055744 paid 0
  total_minimo_rate_max  depósito 58051/58051  retiro 21889/39904  claim 29991/29991  salida 11917/11917  harvest 18058/18058  | pico accW 63835522273802807 total 384 paid 17049110397789256985
ok    fuzz: la ejecución estructurada coincide con el modelo y las invariantes tras cada paso (0 fallos en 1000000 pasos)

85 ok, 0 fallos
```

En la carrera de 1M se ejercieron 701 800 operaciones aceptadas y 88 189 rechazos esperados
(suma de las columnas `ok/total` de los 5 perfiles, 789 989 operaciones efectivas; el resto de
pasos son no-ops cuando un perfil alcanza sus topes de actores/posiciones), con 1 000 000 de
verificaciones completas de estado sin discrepancias. El perfil `presupuesto~u64::MAX` pagó 16 613 993 402 875 924 094 de un
presupuesto de 18 446 744 065 119 617 025; `total_minimo_rate_max` llegó a `accW =
63 835 522 273 802 807` con `total = 384`.

## 3. Reproducibilidad (salida real)

```
$ ./scripts/reproduce.sh
== herramientas ==
Lean (version 4.36.0, x86_64-unknown-linux-gnu, commit 611c117bfaf7b7ae1cfcf246ce6fba31e8f509e9, Release)
cargo 1.100.1 (3acc79c0c 2026-11-05)
rustc 1.100.1 (20ddd0171 2026-11-25)
sha256sum (GNU coreutils) 9.12
== sin 'sorry' en la verificación formal ==
== build limpio (sólo build/: los artefactos de cargo se reutilizan) ==
...
  ELF .so size : 20656 bytes
  output       : build/yield_farm.so
== hash del binario ==
7d0ea6d6c15e9e8b77d4f6710386617680b384a634e25d566b5866255842eb5f  build/yield_farm.so
build/yield_farm.so: La suma coincide
== proofs (lake build + #print axioms) ==
...
== pruebas LiteSVM (fuzz estructurado, 3000 pasos) ==
...
85 ok, 0 fallos
OK: binario, teoremas y pruebas reproducidos.
```

El binario reconstruido desde cero con `rm -rf build && make` tiene el mismo SHA-256 que
`SHA256SUMS` y que el `.so` desplegado en devnet (`logs/sha256.log`; `logs/build.log`).

Logs versionados en `logs/`:

| archivo | contenido |
|---|---|
| `toolchain.log` | versiones de lean, cargo, rustc y sha256sum |
| `build.log` | salida de `make` (lean-svm) |
| `sha256.log` | hash y `sha256sum -c SHA256SUMS` |
| `proofs.log` | `lake build` + `#print axioms` |
| `tests.log` | 85 ok / 0 fallos (fuzz de 3000 pasos) |
| `fuzz-100000-seed1.log` | fuzz estructurado de 100 000 pasos, semilla 1 |
| `fuzz-100000-seed2.log` | fuzz estructurado de 100 000 pasos, semilla 2 |
| `fuzz-1000000-seed7.log` | fuzz estructurado de 1 000 000 de pasos, semilla 7 |

## 4. Limitaciones de esta ronda

* Sigue sin haber prueba de refinamiento bytecode ↔ modelo (limitación conocida del proyector);
  el fuzz es evidencia empírica sobre el `.so` real, no una demostración.
* El modelo diferencial no ve saldos de token: los depósitos por encima del saldo son rechazos
  del SPL Token y quedan fuera de la comparación (las cantidades se acotan por el saldo).
* La reconstrucción reproducible se verificó en esta máquina con las versiones de `logs/toolchain.log`;
  otra versión de lean-svm/Lean puede cambiar el binario.
* El fuzz es determinista para un `(STEPS, SEED)` dado salvo direcciones aleatorias de cuentas
  (que no afectan a la semántica comprobada).
* Sigue pendiente la auditoría externa del binario y el despliegue inmutable.


---

# Ronda: toolchain fijada (Docker), fuzz con CPI/saldos de token, perfil total~u64::MAX, AUDIT.md y cliente TypeScript

Fecha: 2026-12-15. Todo lo que sigue son salidas reales de esta máquina, no descripciones.

## 1. Qué se añadió

* **Dockerfile + .dockerignore** (`Dockerfile`): Debian bookworm, Lean 4.36.0 vía elan,
  rustc/cargo 1.100.1 vía rustup, dependencias fijadas por `lake-manifest.json` y
  `tests/Cargo.lock`; ejecuta `scripts/reproduce.sh` dentro del contenedor.
* **Fuzz diferencial extendido a la CPI de SPL Token** (`tests/src/main.rs`):
  * el modelo lleva ahora el saldo de stake y de recompensas de cada actor;
  * las cantidades de depósito ya **no se acotan por el saldo**: si `amount > saldo` se exige el
    error concreto de la CPI (`Custom(1)` = `InsufficientFunds`) y que el estado no cambie;
  * se exige `ArithmeticOverflow` cuando falla un `checkedAdd` (`amount + stake` o `total + amount`)
    y `Custom(9)` en el sobre-retiro;
  * tras cada paso se comparan los saldos de token del actor tocado y los vaults; al final se
    comprueban todos los saldos de token de todos los actores.
  * sólo se registran posiciones que se inicializaron con éxito (una posición creada con un
    depósito rechazado queda como cuenta sin inicializar, fuera del modelo; no se usa después).
* **Nuevo perfil `total~u64::MAX`**: presupuesto `(2^32−1)²` y 6 actores con
  `u64::MAX/6` tokens de stake cada uno (suma de suministro `u64::MAX−3`).
* **`AUDIT.md`**: paquete de auditoría (teoremas y qué garantiza cada uno, qué no se demuestra,
  vectores económicos no cubiertos, hash/entorno, evidencia del fuzz de 1M, despliegue inmutable).
* **Cliente TypeScript** en `clients/ts/` (`@solana/web3.js` 1.98.4, `@solana/spl-token` 0.4.13):
  CLI con `demo`, `show`, `open`, `deposit`, `withdraw`, `claim`, `exit`, `harvest`, y guía
  `clients/ts/README.md`. `demo` ejecutado en devnet contra el programa desplegado.
* `README.md` actualizado (6 perfiles, CPI, criterio de aceptación, Docker, cliente, AUDIT.md).

## 2. Fuzz estructurado con CPI (salidas reales)

`./scripts/reproduce.sh` (3000 pasos, semilla 1) — 85 ok / 0 fallos, con 6 perfiles:

```
  normal                 depósito 79/140  retiro 67/103  claim 83/83  salida 32/32  harvest 64/64  | pico accW 0 total 20728641 paid 0
  largo                  depósito 97/147  retiro 58/107  claim 82/82  salida 32/32  harvest 63/63  | pico accW 0 total 3298534883612 paid 0
  presupuesto~u64::MAX   depósito 88/153  retiro 58/109  claim 75/75  salida 31/31  harvest 60/60  | pico accW 104517916122277 total 4035225266125012993 paid 847337845978488188
  rate_alto_1_slot       depósito 77/148  retiro 65/91  claim 76/76  salida 40/40  harvest 65/65  | pico accW 0 total 5066549580801618 paid 999999999999
  total_minimo_rate_max  depósito 90/175  retiro 56/87  claim 71/71  salida 25/25  harvest 70/70  | pico accW 54093913159992613 total 228 paid 879887222709311282
  total~u64::MAX         depósito 84/156  retiro 58/98  claim 80/80  salida 31/31  harvest 71/71  | pico accW 25988 total 11913522214270752078 paid 880864483120752110
ok    fuzz: la ejecución estructurada coincide con el modelo y las invariantes tras cada paso (0 fallos en 3000 pasos)

85 ok, 0 fallos
```

Carreras largas regeneradas con el código nuevo:

| log | pasos | semilla | aceptadas | rechazos esperados | resultado |
|---|---|---|---|---|---|
| `logs/fuzz-100000-seed1.log` | 100 000 | 1 | 62 829 | 21 056 | `0 fallos`, 85 ok |
| `logs/fuzz-100000-seed2.log` | 100 000 | 2 | 62 840 | 21 072 | `0 fallos`, 85 ok |
| `logs/fuzz-1000000-seed7.log` | 1 000 000 | 7 | 633 726 | 206 053 | `0 fallos`, 85 ok |

Resumen de la carrera de 1 000 000 (líneas reales del log):

```
  normal                 depósito 26558/48816  retiro 19166/33358  claim 24873/24873  salida 9945/9945  harvest 23199/23199  | pico accW 0 total 24999999 paid 0
  largo                  depósito 27426/48305  retiro 19191/33481  claim 25051/25051  salida 10012/10012  harvest 23237/23237  | pico accW 0 total 4398046511104 paid 0
  presupuesto~u64::MAX   depósito 30278/48020  retiro 19241/32985  claim 25051/25051  salida 9841/9841  harvest 23199/23199  | pico accW 526358156083401779 total 3458764513820540928 paid 16069762940165074460
  rate_alto_1_slot       depósito 29630/48356  retiro 19114/33682  claim 25043/25043  salida 9972/9972  harvest 23179/23179  | pico accW 0 total 4503599627370496 paid 999999999999
  total_minimo_rate_max  depósito 23261/48295  retiro 18781/33358  claim 24968/24968  salida 10012/10012  harvest 23342/23342  | pico accW 962478140980121508 total 256 paid 16385704090187700798
  total~u64::MAX         depósito 32103/48511  retiro 19529/33164  claim 25156/25156  salida 10019/10019  harvest 23349/23349  | pico accW 336286857521793474 total 9223372036854775806 paid 16314042777671161770
ok    fuzz: la ejecución estructurada coincide con el modelo y las invariantes tras cada paso (0 fallos en 1000000 pasos)

85 ok, 0 fallos
```

Picos de 64 bits en las carreras nuevas:
- `presupuesto~u64::MAX` pagó `16 069 762 940 165 074 460` de `18 446 744 065 119 617 025`.
- `total~u64::MAX`: `total` llegó a `9 223 372 036 854 775 806` (1M, semilla 7) y
  `15 484 928 815 522 091 680` (100k, semilla 2).
- `total_minimo_rate_max`: `accW` llegó a `962 478 140 980 121 508` (1M) y
  `680 572 042 364 574 315` (100k, semilla 1).

**Criterio de aceptación de release** (añadido al README): 0 discrepancias en ≥1 000 000 de pasos
con los 6 perfiles y semillas fijas; cualquier discrepancia invalida el binario.

## 3. Docker / toolchain fijada (salida real)

`docker build -t yield-farm-repro .` construyó la imagen paso a paso (descarga de Lean 4.36.0 y
rust 1.100.1 dentro del contenedor) y el paso `RUN ./scripts/reproduce.sh` terminó con salida 0:

```
ok    fuzz: la ejecución estructurada coincide con el modelo y las invariantes tras cada paso (0 fallos en 3000 pasos)

85 ok, 0 fallos
OK: binario, teoremas y pruebas reproducidos.
```

Del contenedor `79e4f54e90de` (exited 0) se extrajeron el binario y los logs
(`logs/docker-container-sha256.log`, `logs/docker-container-tests.log`):

```
7d0ea6d6c15e9e8b77d4f6710386617680b384a634e25d566b5866255842eb5f  build/yield_farm.so
build/yield_farm.so: OK
```

Es decir, el `.so` construido dentro del contenedor con la toolchain fijada es **idéntico** al de
esta máquina y al de devnet. Nota de entorno: el builder legacy de Docker de este equipo (sin
buildx) terminó el `RUN` del contenedor pero se quedó al empaquetar la imagen (`docker build`
quedó colgado tras `Exited (0)`); por eso el binario y los logs se copiaron con `docker cp` desde
el contenedor. En un Docker con buildx `docker build -t yield-farm-repro .` completa la imagen.

## 4. Cliente TypeScript en devnet (salida real)

`npm install && npm run build` compila sin errores (TypeScript strict). `node dist/index.js demo`
contra el programa devnet `GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi` (log completo en
`logs/ts-demo-devnet.log`; hay 429 de RPC intercalados, el cliente reintenta):

```
[0] InitializeFarm Rp1YzVqs... farm 8DxPBGTyMmfMqesDiVNZ8nJSLLA1nQs8aN1aGzkS9bw4 presupuesto 3000000
[1] Deposit 21mtqjdy... total 1000000 stake vault 1000000
    slot de cosecha 533417233 (stop 533417257)
[3] Harvest 5TKNqFRq... last 533417237 accW 1 accF 0
[4] ClaimRewards 3961ycad... cobrado 1600000 paid 1600000
[2] Withdraw 4otxSk38... parcial 400000 total 600000
[5] EmergencyExit 5BBc1ase... total 0 stake del usuario 1000000
OK: demo completa
  farm      8DxPBGTyMmfMqesDiVNZ8nJSLLA1nQs8aN1aGzkS9bw4
  position  3RH3y9fiUJRT1WxFrg9EmB2pSbMD56dVaxvU5uMPAEAD
  cobrado   1600000 de presupuesto 3000000
```

`node dist/index.js show` sobre esa granja (`logs/ts-show-devnet.log`):

```
stake vault        8NpGJsDWXUzR74fD57AEp78pnvzUeRTJV7NTzR6aR4tD saldo 0
reward vault       EYeJHVEeriTcMX8zFnAWQbQehGSQZFfH5ZBNbX1jRfJV saldo 1400000
rate / start / stop 100000 533417227 533417257
last / total / paid 533417248 0 1600000
accW / accF        2 1844674407370955161
presupuesto        3000000
invariante stake   OK
invariante reward  OK
amount / rewards   0 499999
```

Las 6 instrucciones funcionaron en devnet; las firmas reales (con enlaces al explorer) están en
`logs/ts-demo-devnet.log`. Las recompensas de 499 999 asentadas por el `Withdraw` quedan en la
posición porque `EmergencyExit` no toca recompensas (un `claim` posterior las paga).

## 5. AUDIT.md y despliegue inmutable

`AUDIT.md` cubre: (a) tabla de teoremas y garantías; (b) lo que no se demuestra (refinamiento,
compilador, semántica SPL/Token-2022, mints, reloj, upgrade authority, cobertura del fuzz);
(c) 9 vectores económicos no cubiertos; (d) hash y entorno; (e) evidencia del fuzz de 1M y del
cliente en devnet; (f) comandos `--final` para inmutabilidad.

**No se ejecutó el despliegue inmutable**: el documento de actualizaciones lo condiciona al cierre
de la auditoría externa. El comando queda documentado en `AUDIT.md` §8
(`solana program deploy build/yield_farm.so --program-id keys/yield_farm-keypair.json --final --url mainnet-beta`
o `set-upgrade-authority ... --final`).

## 6. Limitaciones de esta ronda

* El refinamiento bytecode ↔ modelo sigue sin demostrarse (hueco formal principal).
* El fuzz ya cubre saldos y errores de la CPI a SPL Token, pero no extensiones Token-2022
  (transfer hooks, transfer fee, permanent delegate, etc.) ni la semántica completa de SPL Token.
* Las carreras nuevas comparten CPU con el build de Docker en esta máquina; la de 1M tardó ~20 min
  de reloj (~15 min de CPU) por eso.
* La imagen Docker no quedó etiquetada en este equipo por el builder legacy; el contenido del
  contenedor y su hash sí quedaron verificados.
* Sigue pendiente la auditoría externa del binario; el despliegue inmutable es el paso siguiente
  una vez cerrada.


---

# Ronda: Docker buildx verificado, Token-2022 rechazado y probado, threat model, finalize.sh y `verify` on-chain

Fecha: 2026-12-15. Todo lo que sigue son salidas reales de esta máquina.

## 1. Qué se añadió

* **Docker buildx verificado** (`logs/docker-buildx.log`): se instaló el plugin
  `docker-buildx v0.39.1` en `~/.docker/cli-plugins/` (el entorno no lo traía) y se ejecutó
  `docker buildx build --load --progress=plain -t yield-farm-repro .`; la imagen quedó creada y
  `docker run --rm yield-farm-repro sha256sum build/yield_farm.so` da el hash esperado.
  El build se lanzó antes de añadir las 9 pruebas de Token-2022, por lo que su
  `RUN ./scripts/reproduce.sh` muestra `85 ok, 0 fallos` (el binario no cambia; el código actual da
  `94 ok, 0 fallos` y el hash es el mismo).
* **Token-2022: decisión = rechazo explícito en el programa (ya existía) + pruebas.** `checkToken`
  llama a `mintExts`, que sólo admite extensiones de tipo 18–23 (metadatos/grupos); cualquier
  extensión que altere transferencias o dé poderes de delegado/congelación produce
  `E.badMint = Custom(7)`. Se añadió `token2022_tests` (9 comprobaciones):
  * `InitializeFarm` con `reward_mint` que tiene extensión TransferHook (14) → `Custom(7)`;
  * `ClaimRewards` rechaza tipos 1 (transfer fee), 6 (default account state), 10 (interest
    bearing), 12 (permanent delegate), 14 (transfer hook) y 15 (transfer hook account) →
    `Custom(7)`;
  * el tipo 18 (metadata pointer) pasa el filtro de `badMint` (falla después en la CPI por usar en
    el test una cuenta SPL Token clásica, error `IncorrectProgramId`).
  No se añadió un teorema Lean nuevo: `checkToken`/`mintExts` está en la mónada `SolanaM` de
  `Program.lean`, fuera de `Model.lean`; la propiedad queda cubierta por pruebas deterministas y
  documentada en `THREAT_MODEL.md` §4.
* **`THREAT_MODEL.md`**: 18 vectores con (¿aplica?, por qué, mitigación/evidencia, estado):
  slots, congestión, front-running/sandwich, extensiones Token-2022, mints con freeze authority,
  transfer fee, reentrancy, spam de cuentas, cuentas de token especiales, confusión de cuentas,
  redondeo, límite de recompensas, salida, admin, capital no reclamado, depósitos tardíos/flash
  loans, upgrade authority y refinamiento/compilador.
* **`scripts/finalize.sh`**: `--final` con red de seguridad; por defecto dry-run (verifica
  `SHA256SUMS`, consulta el programa, descarga el desplegado con `solana program dump`, exige que
  su SHA-256 == local y que el firmante == authority, y muestra el comando). Con `--execute`
  ejecuta `set-upgrade-authority --final` (o `deploy --final` si el programa no existe), verifica
  después que la authority es nula y el hash en cadena, y registra todo en `logs/finalize.log`.
  **Solo se ejecutó el dry-run** (`logs/finalize-dryrun.log`), como pide la actualización (no se
  renuncia a la authority antes de la auditoría).
* **Cliente TS `verify <farm>`** (`clients/ts/src/index.ts`, guía actualizada): recorre todas las
  posiciones de la granja vía `getProgramAccounts` (filtros `memcmp` por magic `YFPOS001` y `farm`),
  reconstruye en BigInt `acc` y lo debido por posición con el mismo modelo que `Model.lean` y
  verifica: `stake vault == total == Σ amounts`, `reward vault ≥ Σ owed`,
  `paid + Σ owed ≤ budget`, `reward vault + paid == budget`, `mark ≤ acc`. Salida real en devnet
  (`logs/ts-verify-devnet.log`): todas `ok`, `OK: invariantes verificadas on-chain`.
* **Notas en `clients/ts/README.md`**: `accF` grande es la fracción canónica (`< S`, teorema
  `reach_accF_lt`), no un error; las recompensas liquidadas por `Withdraw` quedan en `rewards`
  hasta `ClaimRewards` (y `EmergencyExit` no las toca; `claim` posterior las paga).
* **README**: criterio de aceptación con la nota de determinismo (semillas de direcciones
  aleatorias no afectan a la semántica comprobada); 94/94; enlace a `THREAT_MODEL.md` y
  `scripts/finalize.sh`.

## 2. Docker buildx (salidas reales)

```
$ docker buildx version
github.com/docker/buildx v0.39.1 334b63fe2bb0f0e89a8fd067704a0d113f57ec25

$ docker buildx build --load --progress=plain -t yield-farm-repro .
...
#13 3129.3 ok    fuzz: la ejecución estructurada coincide con el modelo y las invariantes tras cada paso (0 fallos en 3000 pasos)
#13 3129.3
#13 3129.3 85 ok, 0 fallos
#13 3129.3 OK: binario, teoremas y pruebas reproducidos.
#13 DONE 3129.7s
...
#14 naming to docker.io/library/yield-farm-repro:latest done
#14 DONE 1604.3s
exit=0

$ docker run --rm yield-farm-repro sha256sum build/yield_farm.so
7d0ea6d6c15e9e8b77d4f6710386617680b384a634e25d566b5866255842eb5f  build/yield_farm.so
```

El build tardó ~52 min de reloj (Lean 4.36.0 + compilación de tests dentro del contenedor) y la
exportación/unpacking de la imagen ~1.7 GB otros ~27 min; el hash coincide con el binario local y
el de devnet. El log completo está en `logs/docker-buildx.log` (incluye la ejecución de
`docker run` al final).

## 3. Pruebas LiteSVM (salida real)

Con `token2022_tests` el recuento pasa de 85 a **94 ok, 0 fallos** (`logs/tests.log`):

```
ok    token-2022: InitializeFarm rechaza reward mint con transfer hook (Custom(7)) (rechazado: InstructionError(0, Custom(7)))
ok    token-2022: ClaimRewards rechaza extensión tipo 1 (transfer fee) con Custom(7) (rechazado: InstructionError(0, Custom(7)))
ok    token-2022: ClaimRewards rechaza extensión tipo 6 (default account state) con Custom(7) (rechazado: InstructionError(0, Custom(7)))
ok    token-2022: ClaimRewards rechaza extensión tipo 10 (interest bearing) con Custom(7) (rechazado: InstructionError(0, Custom(7)))
ok    token-2022: ClaimRewards rechaza extensión tipo 12 (permanent delegate) con Custom(7) (rechazado: InstructionError(0, Custom(7)))
ok    token-2022: ClaimRewards rechaza extensión tipo 14 (transfer hook) con Custom(7) (rechazado: InstructionError(0, Custom(7)))
ok    token-2022: ClaimRewards rechaza extensión tipo 15 (transfer hook account) con Custom(7) (rechazado: InstructionError(0, Custom(7)))
ok    token-2022: la extensión 18 (metadata pointer) pasa el filtro de badMint (cadena Err("InstructionError(0, IncorrectProgramId)"))
...
94 ok, 0 fallos
```

Carreras largas regeneradas con el código actual (mismos números de operaciones; `94 ok`):

| log | pasos | semilla | aceptadas | rechazos esperados | resultado |
|---|---|---|---|---|---|
| `logs/fuzz-100000-seed1.log` | 100 000 | 1 | 62 829 | 21 056 | `0 fallos`, 94 ok |
| `logs/fuzz-100000-seed2.log` | 100 000 | 2 | 62 840 | 21 072 | `0 fallos`, 94 ok |
| `logs/fuzz-1000000-seed7.log` | 1 000 000 | 7 | 633 726 | 206 053 | `0 fallos`, 94 ok |

## 4. Cliente TS `verify` en devnet (salida real)

```
$ node dist/index.js verify 8DxPBGTyMmfMqesDiVNZ8nJSLLA1nQs8aN1aGzkS9bw4
verify granja 8DxPBGTyMmfMqesDiVNZ8nJSLLA1nQs8aN1aGzkS9bw4 — slot 533443337 — posiciones 1
acc alcanzado   accW 2 accF 1844674407370955161
ok   stake vault == total == Σ amounts (vault 0, total 0, Σ amounts 0)
ok   reward vault >= Σ owed (vault 1400000, Σ owed 499999)
ok   paid + Σ owed <= presupuesto (paid 1600000 + owed 499999 <= 3000000)
ok   reward vault + paid == presupuesto (1400000 + 1600000 == 3000000)
ok   mark <= acc en todas las posiciones (0 posiciones con mark > acc)
OK: invariantes verificadas on-chain
```

## 5. finalize.sh en dry-run (salida real)

```
$ scripts/finalize.sh --dry-run
== finalize 2026-12-15T19:17:02Z cluster=devnet program=GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi execute=0 ==
== 1. hash local ==
build/yield_farm.so: La suma coincide
local: 7d0ea6d6c15e9e8b77d4f6710386617680b384a634e25d566b5866255842eb5f
== 2. estado del programa en devnet ==
...
  "authority": "2n6a2sv67QWaCteydvsAfQEHfPriYQepTCTg9XcdH9Tq",
...
== 3. el binario desplegado coincide con el local ==
desplegado: 7d0ea6d6c15e9e8b77d4f6710386617680b384a634e25d566b5866255842eb5f
OK: hash desplegado == hash local
== 4. el firmante es la upgrade authority ==
firmante: 2n6a2sv67QWaCteydvsAfQEHfPriYQepTCTg9XcdH9Tq
OK: firmante == authority
== DRY-RUN: no se ejecuta nada. Para finalizar de verdad usa --execute ==
solana program set-upgrade-authority GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi --final --keypair /home/aethel117/.config/solana/id.json --url devnet
```

No se ejecutó `--execute`: el programa desplegado en devnet sigue con authority (decisión
explícita hasta cerrar la auditoría externa).

## 6. Prueba de refinamiento parcial: considerada, no ejecutada

Se revisó `Spec/AUTO.md` de `lean-solana-kit` v0.2.0: el proyector cubre programas pequeños con
Kit (contador, vault, templates, `mulDiv128Slow`), pero un programa que aísle `accrue` necesita
todavía escribir la fuente mínima, sus teoremas y una prueba de refinamiento; no se intentó en
esta ronda para no dejar un artefacto a medias. Queda como el hueco formal principal y el
siguiente candidato natural (`accrue` es la función crítica de contabilidad).

## 7. Limitaciones de esta ronda

* El refinamiento bytecode ↔ modelo sigue sin demostrarse.
* El rechazo de extensiones Token-2022 está probado en LiteSVM, no demostrado en Lean
  (`checkToken` está fuera de `Model.lean`).
* El log de buildx se capturó antes de añadir las 9 pruebas de Token-2022; el hash del `.so` no se
  ve afectado (las pruebas no cambian el programa) y el código actual da 94 ok.
* Sigue pendiente la auditoría externa; `finalize.sh --execute` es el paso posterior.


---

# Ronda: política Token-2022 demostrada en Lean, binario 20 672 actualizado en devnet, Token-2022 real positivo, buildx 102 y verify activo

Fecha: 2026-12-15. Todo lo que sigue son salidas reales de esta máquina.

## 1. Qué se añadió

* **`YieldFarm/TokenPolicy.lean` (nuevo):** parser puro del TLV Token-2022
  (`mintExtsOK : Nat → List UInt8 → Bool`) y teoremas:
  * `mintExtsOK_rejects_dangerous`: si el recorrido alcanza una entrada con tipo fuera de 18–23
    (`ReachesDangerous tlv`), `mintExtsOK fuel tlv = false` — **no depende de ningún axioma**;
  * `mintExtsOK_accepts_safe`: si todas las entradas alcanzadas son 18–23 y termina/queda <4 bytes
    (`SafeTLV`), devuelve `true` — depende sólo de `propext`;
  * ejemplos por `decide`: 1, 6, 10, 12, 14, 15 → `false`; 18..23 → `true`; tipo 14 tras 18 → `false`.
  `YieldFarm/Program.lean` ahora importa `YieldFarm.TokenPolicy` y `mintExts` usa el predicado puro
  `TokenPolicy.allowedExt` en cada entrada (el `.so` cambia: 2542 instrucciones, 20 672 bytes).
* **Binario nuevo desplegado en devnet:** `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`
  (20 672 bytes); `SHA256SUMS` actualizado; upgrade por la authority de devnet
  (firma `2pudauaWWT9A7rWrEg7dVof3JbZfKhJYi36y1Nne6ktSuDmRL4RXVgzfvocT3bRDS2gGTftnmSyuvgQeAm8qrNVw`,
  lastDeploySlot `533474036`); `solana program dump` coincide con el local.
* **Token-2022 real positivo (`token2022_success_tests`):** mints Token-2022 reales creados en
  LiteSVM con extensión MetadataPointer (tipo 18) inicializada; `InitializeFarm`, `Deposit` (1000),
  `ClaimRewards` (100 000 = 1000/slot × 100 slots) y `Withdraw` (1000) completan por la CPI real
  de Token-2022 de LiteSVM (nueva dependencia de test `spl-token-2022 8.0.1`, `solana-pubkey 2.4.0`).
* **Dockerfile multi-stage:** etapa `build` (toolchain fijada + `reproduce.sh`) y etapa `artifact`
  mínima con `.so`, `logs/`, `SHA256SUMS` y documentación. Imagen resultante **127 MB** (antes
  1.71 GB). Buildx verificado y log en `logs/docker-buildx-102.log`.
* **`verify` con granja activa:** cliente TS `demo-active` (2 posiciones activas, la segunda con
  recompensas pendientes) + `verify` sobre esa granja (`logs/ts-verify-devnet-active.log`).
* **`AUDIT.md`:** sección «Comandos de re-verificación» (reproduce, test, proofs, docker run,
  verify, program show/dump, finalize dry-run y teoremas con `#print axioms`).
* **`THREAT_MODEL.md`:** lista blanca deliberada explicada (por qué se rechazan también
  extensiones benignas / por qué ImmutableOwner(7), MemoTransfer(8), CpiGuard(11) no son de mint
  y cómo afectan a cuentas de usuario), y referencia a la demostración en Lean.
* **`README.md`:** 102/102, binario de 20 672 bytes y hash nuevo, TokenPolicy, Token-2022 real
  positivo, Docker multi-stage, `verify` activo.

## 2. Verificación formal (salida real)

```
$ lake build
Build completed successfully (78 jobs).

$ lake env lean scripts/axioms.lean | tail -2
'YieldFarm.TokenPolicy.mintExtsOK_rejects_dangerous' does not depend on any axioms
'YieldFarm.TokenPolicy.mintExtsOK_accepts_safe' depends on axioms: [propext]
```

`make proofs` completo en `logs/proofs.log`; sin `sorry`.

## 3. Compilación y despliegue (salida real)

```
[lean-svm] Compiled YieldFarm.entrypoint (sBPF v3)
  instructions : 2542 (helpers: 22)
  .text size   : 20336 bytes
  .rodata size : 0 bytes
  stack frame  : 400 bytes (spills: 114)
  heap alloc   : 0 bytes (zero-allocation)
  ELF .so size : 20672 bytes
  output       : build/yield_farm.so

$ ./scripts/reproduce.sh
exit=0
$ cat logs/sha256.log
00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185  build/yield_farm.so
build/yield_farm.so: La suma coincide

$ solana program deploy build/yield_farm.so --program-id keys/yield_farm-keypair.json --url devnet
Signature: 2pudauaWWT9A7rWrEg7dVof3JbZfKhJYi36y1Nne6ktSuDmRL4RXVgzfvocT3bRDS2gGTftnmSyuvgQeAm8qrNVw

$ solana program show --output json GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi --url devnet
  "authority": "2n6a2sv67QWaCteydvsAfQEHfPriYQepTCTg9XcdH9Tq",
  "lastDeploySlot": 533474036,
  "dataLen": 20672,
```

`solana program dump` del programa desplegado = `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`
(igual al local).

## 4. Pruebas LiteSVM (salida real: 102 ok, 0 fallos)

```
ok    token-2022 real: InitializeFarm con mints MetadataPointer
ok    token-2022 real: Deposit (1000) por la CPI de Token-2022
ok    token-2022 real: el stake vault tiene 1000
ok    token-2022 real: ClaimRewards por la CPI de Token-2022
ok    token-2022 real: cobra 100 000 (1000/slot × 100 slots)
ok    token-2022 real: Withdraw (1000) por la CPI de Token-2022
ok    token-2022 real: el usuario recupera su stake
ok    token-2022 real: stake vault a 0
...
102 ok, 0 fallos
```

Carreras largas regeneradas con el binario nuevo (`102 ok` en todas; mismos números de operaciones):
100k semillas 1 y 2 (62 829/21 056 y 62 840/21 072 aceptadas/rechazos) y 1M semilla 7
(633 726 / 206 053), `0 fallos` (`logs/fuzz-*.log`). La de 1M tardó ~1 h de reloj porque compartió
CPU con el build de Docker; el resultado fue `0 fallos en 1000000 pasos`.

## 5. Docker buildx multi-stage (salida real, `logs/docker-buildx-102.log`)

```
$ docker buildx build --load --progress=plain -t yield-farm-repro .
...
#14 3229.0 102 ok, 0 fallos
...
#23 DONE 3.0s
exit=0

$ docker run --rm yield-farm-repro sha256sum build/yield_farm.so
00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185  build/yield_farm.so
$ docker run --rm yield-farm-repro tail -n 2 logs/tests.log
102 ok, 0 fallos
$ docker images yield-farm-repro
yield-farm-repro:latest 127MB
```

El `.so` construido dentro del contenedor coincide con el local y el de devnet; la imagen baja de
1.71 GB a 127 MB (etapa final con sólo artefacto/logs/hash/docs).

## 6. Cliente TS: granja activa y verify (salida real)

`node dist/index.js demo-active` (`logs/ts-demo-active-devnet.log`):

```
farm 7mj5X6veu4cYajMmS9B81eHvunY8YZSCfSNWrSR8Xygd
pos1 HMaaaVvLKpe5xwxLpDHicsgD4gGgDEnFpFSeR3Ded7Ar
pos2 5Zwda1T422B6VuJ7fNuWc2JM6SrtN26jDLyPCWMRsjyT
total 1500000 paid 1266666 reward cobrado pos1 1266666
OK: demo-active (2 posiciones activas, pos2 con recompensas pendientes)
```

`node dist/index.js verify 7mj5X6veu4cYajMmS9B81eHvunY8YZSCfSNWrSR8Xygd`
(`logs/ts-verify-devnet-active.log`):

```
verify granja 7mj5X6veu4cYajMmS9B81eHvunY8YZSCfSNWrSR8Xygd — slot 533475215 — posiciones 2
acc alcanzado   accW 2 accF 12297829382473034410
ok   stake vault == total == Σ amounts (vault 1500000, total 1500000, Σ amounts 1500000)
ok   reward vault >= Σ owed (vault 2733334, Σ owed 2733333)
ok   paid + Σ owed <= presupuesto (paid 1266666 + owed 2733333 <= 4000000)
ok   reward vault + paid == presupuesto (2733334 + 1266666 == 4000000)
ok   mark <= acc en todas las posiciones (0 posiciones con mark > acc)
OK: invariantes verificadas on-chain
```

Ahora el ejemplo tiene 2 posiciones activas, `total = 1 500 000 > 0` y `Σ owed = 2 733 333 > 0`.

## 7. finalize.sh --dry-run (salida real, binario nuevo)

```
$ ./scripts/finalize.sh --dry-run
local: 00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185
...
desplegado: 00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185
OK: hash desplegado == hash local
OK: firmante == authority
== DRY-RUN: no se ejecuta nada. Para finalizar de verdad usa --execute ==
solana program set-upgrade-authority GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi --final --keypair /home/aethel117/.config/solana/id.json --url devnet
```

No se ejecutó `--execute` (sigue condicionado a la auditoría externa).

## 8. Limitaciones de esta ronda

* La prueba de refinamiento parcial de `accrue` sigue **pendiente** (no iniciada en esta ronda).
* La demostración de `TokenPolicy` cubre el parser puro sobre listas de bytes; el bucle que lee la
  memoria en `Program.mintExts` (mónada `SolanaM`) no está refinado formalmente a `mintExtsOK`; se
  cubre con `token2022_tests` y `token2022_success_tests`.
* La lista blanca de extensiones sigue siendo conservadora (sólo 18–23); ampliarla exigiría cambiar
  `TokenPolicy.allowedExt`/`Program.mintExts` y volver a demostrar el teorema.
* Auditoría externa y `finalize.sh --execute` siguen pendientes.


---

# Ronda: intento de refinamiento parcial de `accrue`, argumento SolanaM↔TokenPolicy, censo Token-2022, caché Docker y `accF/S` en verify

Fecha: 2026-12-15. Todo lo que sigue son salidas reales de esta máquina.

## 1. Qué se añadió

* **`YieldFarm/AccrueRefines.lean` (nuevo): intento parcial real de refinamiento de `accrue`.**
  Se demuestran en Lean, contra `Program.accrue` (mónada `SolanaM`) y la función pura
  `Model.accrue`, las dos ramas tempranas:
  * `accrue_early_le_last`: si `t = min now endSlot ≤ last`, `Program.accrue` devuelve
    `(last, accF, accW)` sin cambiar el estado (ramas `t ≤ f.last` del modelo);
  * `accrue_empty_total`: si `t > last` y `total = 0`, devuelve `(t, accF, accW)` (sólo avanza
    `last`; `acc` no cambia), como `Model.accrue`.
  Axiomas: `[propext, Classical.choice, Quot.sound]` (los estándar; los teoremas de TokenPolicy
  usan menos). La rama general (con `checkedMul64`, `mulDiv64`, `checkedAdd64` y acarreo de dos
  palabras) y el refinamiento bytecode quedan **sin demostrar**; en el módulo se documenta por qué:
  falta desenrollar los `if` de la mónada y relacionar `(accF', accW')` con `ac + ⌊r·S/total⌋`
  (`fixed_point_step` da la aritmética pero no como igualdad de la tripleta), y `Spec/AUTO.md` de
  lean-solana-kit v0.2.0 lista `checkedMul64` y los bucles fuera de account-walk/div/zero como
  fuera del alcance de `lsk prove` (`bytecode: NOT PROVEN`). `lake build` compila los 80 jobs.
* **Correspondencia `SolanaM` ↔ `TokenPolicy`: argumento informal en `AUDIT.md`** (§ Política
  Token-2022): se recorren los 5 casos de `Program.mintExts` (`fuel = 0`, `len < off+4`, `t = 0`,
  `18 ≤ t ≤ 23` con `off+4+l`, otro) y se emparejan uno a uno con los patrones de `mintExtsOK`
  (offset 166, `tlvType` little-endian, `List.drop`, combustible 8, lecturas sin cambio de estado),
  indicando el lema pendiente (`mintExts_reads_exactly_tlv`, una lema de lectura de memoria).
* **Censo empírico de extensiones Token-2022 en mainnet** (`scripts/token2022_census.cjs`,
  salida `logs/token2022-mainnet-census.json`): lista verificada de Jupiter (3 852 tokens;
  2 532 mints Token-2022) + `getMultipleAccounts` en mainnet-beta + parseo del TLV desde 166:
  * 4 mints sin extensiones, 267 sólo con extensiones 18–23 → **271 aceptados (10,7 %)** por la
    granja; 2 261 (89,3 %) con alguna extensión fuera de 18–23 → rechazados por `badMint`.
  * Tipos más frecuentes: 18 MetadataPointer 2512, 19 TokenMetadata 2512, 14 TransferHook 2187,
    4 ConfidentialTransferMint 2171, 26 Pausable 2171, 6 DefaultAccountState 2169,
    25 ScaledUiAmount 2161, 12 PermanentDelegate 1691; 1 TransferFeeConfig 91, etc.
  * Documentado en `THREAT_MODEL.md` §4: la whitelist es segura pero muy restrictiva; ampliarla
    exige cambiar política + tests + re-demostrar. Límite: muestra de Jupiter, no censo de cadena.
* **Dockerfile con capa de dependencias y `--mount=type=cache`:** se copian
  `lean-toolchain/lakefile.toml/lake-manifest.json` y se ejecuta `lake build Kit && lake exe
  lean-svm --help` antes de copiar el código; `reproduce.sh` corre con cachés de `.lake`,
  `tests/target` y registros de cargo. Logs: `logs/docker-buildx-102-cache.log` (primera vez:
  dependencias 1423 s + `reproduce.sh` 1012 s) y `logs/docker-buildx-102-cache2.log` (segunda vez
  tras cambiar documentación: `#15 DONE 42.8s`, exit 0, `102 ok`, mismo hash y `docker run ...
  sha256sum` = `00291c9e…a7185`). Imagen final sigue en 127 MB.
* **Cliente TS `verify`:** imprime `accF/S` redondeado a 4 decimales (`accF 12297829382473034410
  (accF/S = 0.6667)` en `logs/ts-verify-devnet-active.log`).
* **`AUDIT.md` §12 «Gaps formales conocidos»:** tabla con (a) refinamiento bytecode↔modelo,
  (b) correspondencia SolanaM↔TokenPolicy, (c) refinamiento parcial de `accrue`, (d) semántica
  SPL/Token-2022, (e) riesgos económicos del THREAT_MODEL, (f) impacto de la lista blanca.

## 2. Refinamiento parcial de `accrue` (salida real)

```
$ lake build
✔ [76/80] Built YieldFarm.AccrueRefines (2.5s)
✔ [78/80] Built YieldFarm (2.2s)
Build completed successfully (80 jobs).

$ lake env lean scripts/axioms.lean | tail -4
'YieldFarm.TokenPolicy.mintExtsOK_rejects_dangerous' does not depend on any axioms
'YieldFarm.TokenPolicy.mintExtsOK_accepts_safe' depends on axioms: [propext]
'YieldFarm.Refines.accrue_early_le_last' depends on axioms: [propext, Classical.choice, Quot.sound]
'YieldFarm.Refines.accrue_empty_total' depends on axioms: [propext, Classical.choice, Quot.sound]
```

## 3. Censo Token-2022 (salida real del script)

```
{
  "observed": "2026-12-15T22:29:40.508Z",
  "rpc": "https://api.mainnet-beta.solana.com",
  "population": "Jupiter verified token list (https://lite-api.jup.ag/tokens/v2/tag?query=verified)",
  "totalVerifiedTokens": 3852,
  "token2022Mints": 2532,
  "token2022ShareOfVerified": 65.73,
  "mintsWithoutMintExtensions": 4,
  "mintsWithOnlyExtensions18to23": 267,
  "mintsWithAnyExtensionOutside18to23": 2261,
  "extensionTypeCounts": {
    "1": 91, "3": 22, "4": 2171, "6": 2169, "10": 2, "12": 1691,
    "14": 2187, "16": 24, "18": 2512, "19": 2512, "25": 2161, "26": 2171, "28": 7
  }
}
```

(`getProgramAccounts` sobre Token-2022 está rechazado por los RPC públicos; el censo usa
`getMultipleAccounts` mint a mint sobre la lista verificada de Jupiter.)

## 4. Docker con caché (salida real, `logs/docker-buildx-102-cache2.log`)

```
#13 DONE 1423.7s     # (primera vez: lake build Kit + lean-svm -> caché)
#15 DONE 1012.3s     # (primera vez: reproduce.sh con cachés)
#15 DONE 42.8s       # (segunda vez tras cambiar documentación: reproduce.sh reutiliza todo)
exit=0
102 ok, 0 fallos
docker run --rm yield-farm-repro sha256sum build/yield_farm.so
00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185  build/yield_farm.so
```

## 5. verify con `accF/S` (salida real)

```
acc alcanzado   accW 2 accF 12297829382473034410 (accF/S = 0.6667)
ok   stake vault == total == Σ amounts (vault 1500000, total 1500000, Σ amounts 1500000)
ok   reward vault >= Σ owed (vault 2733334, Σ owed 2733333)
ok   paid + Σ owed <= presupuesto (paid 1266666 + owed 2733333 <= 4000000)
ok   reward vault + paid == presupuesto (2733334 + 1266666 == 4000000)
ok   mark <= acc en todas las posiciones (0 posiciones con mark > acc)
OK: invariantes verificadas on-chain
```

## 6. Estado del binario

`build/yield_farm.so` no cambió en esta ronda (el programa no se tocó): 20 672 bytes, SHA-256
`00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`; `reproduce.sh` reconstruye
el mismo hash, devnet sigue en ese binario y `logs/tests.log` da `102 ok, 0 fallos`.

## 7. Limitaciones y pendientes

* Refinamiento parcial de `accrue`: sólo las dos ramas tempranas; la rama general y la prueba de
  refinamiento bytecode (`lsk prove`) siguen pendientes.
* Correspondencia SolanaM↔TokenPolicy: argumento informal; falta el lema formal de lectura de
  memoria (`mintExts_reads_exactly_tlv`).
* Censo: muestra de la lista verificada de Jupiter, no de toda la cadena; la whitelist conservadora
  rechaza ~89,3 % de los mints Token-2022 de esa muestra.
* Auditoría externa y `scripts/finalize.sh --execute` siguen pendientes (condicionado a la auditoría).


---

# Ronda: decisión de whitelist Token-2022 con censo de configuraciones, lemas de lectura/truncamiento y alcance de auditoría

Fecha: 2026-12-16. Salidas reales de esta máquina.

## 1. Decisión de whitelist Token-2022 (opción a)

Se amplió `scripts/token2022_census.cjs` para parsear la configuración de cada extensión
(layouts de `spl-token-2022` 6.0.0/8.0.1; las longitudes observadas coinciden: 108, 65, 1, 52, 32,
64, 129, 56, 33, 32) y clasificar cada mint rechazado en `inertNow`, `immutableInert` y `active`.
Salida nueva en `logs/token2022-mainnet-census.json` y resumen en
`logs/token2022-mainnet-census-summary.txt`:

```
rejected 2261
allBadInertNow 4        (0.18 %)
allBadInertImmutable 1  (0.04 %)
hasActiveConfig 2257    (99.82 %)
totalAcceptableInertNow 275 (10.9 % de 2532)
totalAcceptableImmutableInert 272
```

Por extensión (totales / inertes hoy / inertes inmutables / activos / inertes-mutables):
14 TransferHook 2187/2177/0/10/2177; 12 PermanentDelegate 1691/0/0/1691/0;
4 ConfidentialTransferMint 2171/0/0/2171/0; 26 Pausable 2171/2171/0/0/2171;
6 DefaultAccountState 2169/2166/2166/3/0; 25 ScaledUiAmount 2161/1158/0/1003/1158;
1 TransferFeeConfig 91/13/1/78/12; 16 ConfidentialTransferFee 24/0/0/24/0;
3 MintCloseAuthority 22/0/0/22/0; 28 ConfidentialMintBurn 7/0/0/7/0;
10 InterestBearingConfig 2/0/0/2/0.

**Decisión (documentada en `THREAT_MODEL.md` §4 y `AUDIT.md` §13):** mantener la opción (a),
whitelist estricta 18–23 (SPL Token clásico o Token-2022 con metadatos/grupos). Ampliar a
configuraciones inertes (opción b) sólo añadiría 4 mints (275 vs 271) y las configuraciones
inertes son casi todas mutables después; aceptar todo (opción c) se descarta por riesgo de hook,
delegate o pausa activos. Además el script ahora descarga la lista de Jupiter si `/tmp/jup.json`
no existe.

## 2. Avance formal en `SolanaM` ↔ `TokenPolicy`

Nuevo `YieldFarm/TokenPolicyRefines.lean` y dos lemas en `TokenPolicy.lean`:

```
$ lake build
Build completed successfully (82 jobs).

$ lake env lean scripts/axioms.lean | tail -6
'YieldFarm.TokenPolicy.mintExtsOK_short' depends on axioms: [propext, Quot.sound]
'YieldFarm.TokenPolicy.mintExtsOK_overshoot' depends on axioms: [propext, Quot.sound]
'YieldFarm.TokenPolicyRefines.readU16_toNat_tlvType' depends on axioms: [propext, Quot.sound]
'YieldFarm.TokenPolicyRefines.readU16_eq_tlvType_mem' depends on axioms: [propext, Quot.sound]
'YieldFarm.TokenPolicy.mintExtsOK_rejects_dangerous' does not depend on any axioms
'YieldFarm.TokenPolicy.mintExtsOK_accepts_safe' depends on axioms: [propext]
```

- `readU16_toNat_tlvType` / `readU16_eq_tlvType_mem`: `SvmState.readU16` es exactamente el u16
  little-endian de `tlvType` sobre `s.mem a`, `s.mem (a+1)`.
- `mintExtsOK_short`: menos de 4 bytes restantes + combustible positivo → `true`.
- `mintExtsOK_overshoot`: entrada permitida con `l ≥ rest.length` y combustible ≥ 2 → `true`
  (captura el salto de `l` más allá de `len`).
- Sigue abierto (`AUDIT.md` §12.b y §13.c): el corte de memoria `len - off` como `List UInt8` y la
  inducción del bucle `Program.mintExts` con `fuel = 8`. Se documentó el orden de chequeos
  (`fuel = 0` antes que `len < off+4`: con combustible 8 se aceptan como mucho 7 entradas
  permitidas seguidas de terminador; 8 entradas permitidas fallan).

## 3. Documentación de auditoría

- `AUDIT.md` §12.c: entrada explícita de la rama general de `accrue` (no refinada; `lsk prove` no
  cubre `checkedMul64`/`mulDiv64`/bucles; dos ramas triviales demostradas; cubierta por fuzz 1M y
  prueba diferencial contra `Model.accrue`).
- `AUDIT.md` §12.b y §12.f actualizados con los lemas nuevos y la decisión de whitelist.
- `AUDIT.md` §13 nuevo: **alcance propuesto de auditoría** con (a) binario 20 672 bytes y hash
  `00291c9e…a7185`, (b) teoremas a re-probar con `#print axioms`, (c) gaps formales esperados,
  (d) 18 vectores del THREAT_MODEL, (e) decisión de whitelist 18–23, y fuera de alcance.

## 4. Reproducción

`./scripts/reproduce.sh` exit 0; `build/yield_farm.so` sigue en 20 672 bytes con SHA-256
`00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`; `logs/tests.log`:
`102 ok, 0 fallos`; `logs/proofs.log` con los 4 teoremas nuevos y sus axiomas.


---

# Ronda: cierre formal de `mintExts_reads_exactly_tlv`, `mintExts_fuel_bound`, plan de whitelist y AUDIT_PACKAGE

Fecha: 2026-12-16 (CST). Salidas reales de esta máquina.

## 1. Cierre formal de la correspondencia `SolanaM` ↔ `TokenPolicy`

`YieldFarm/TokenPolicyRefines.lean` demuestra ahora el **bucle completo** de `Program.mintExts`:

```
theorem mintExts_reads_exactly_tlv (d len off fuel : UInt64) (s : SvmState)
    (hLen : len.toNat + 70000 < 2 ^ 64) (hOff : off.toNat + 4 < 2 ^ 64) :
    YieldFarm.mintExts d len off fuel s =
      (if YieldFarm.TokenPolicy.mintExtsOK fuel.toNat (bytesAt s d off.toNat len.toNat)
        then .ok () s else .err YieldFarm.E.badMint s)
```

y su instancia de `checkToken`:

```
theorem mintExts_166_reads_exactly_tlv (d len : UInt64) (s : SvmState)
    (hLen : len.toNat + 70000 < 2 ^ 64) :
    YieldFarm.mintExts d len 166 8 s =
      (if YieldFarm.TokenPolicy.mintExtsOK 8 (bytesAt s d 166 len.toNat)
        then .ok () s else .err YieldFarm.E.badMint s)
```

Piezas de la prueba (todas en `TokenPolicyRefines.lean`, sin `sorry`):
`bytesAt` (corte de memoria `[s.mem (d+off), …]` de longitud `len - off`), `bytesAt_length`,
`bytesAt_drop`, `bytesAt_head2_nat`, `bytesAt_head4_nat`, `bytesAt_head4_u`,
`toNat_add_of_lt`, `toNat_sub_one`, `ofNat_add_const`, `mem_prefix1`, `mem_prefix_add1/2/3`,
`toNat_off_add4`, `toNat_off_add4_l`; e inducción fuerte sobre `fuel.toNat` usando
`readU16_toNat_tlvType`, `mintExtsOK_short`, `mintExtsOK_overshoot` y el teorema nuevo
`mintExtsOK_fuel_bound`. Las cotas `len + 70000 < 2^64` y `off + 4 < 2^64` son holgadas para
cualquier cuenta de Solana real. El estado `s` no cambia (las lecturas son puras).

Nuevo teorema de límite de combustible (`YieldFarm/TokenPolicy.lean`), pedido por la ronda anterior:

```
theorem mintExtsOK_fuel_bound (k : Nat) :
    mintExtsOK (k + 1) (allowedEntries k ++ [0, 0, 0, 0]) = true ∧
    mintExtsOK k (allowedEntries k ++ [0, 0, 0, 0]) = false
```

(alias `mintExts_fuel_bound`). Formaliza que con combustible `k+1` se aceptan `k` entradas
permitidas seguidas de terminador y con `k` no, porque `fuel = 0` se comprueba antes que
`len < off + 4`.

Salida real de axiomas (`lake env lean scripts/axioms.lean`, `logs/proofs.log`):

```
'YieldFarm.TokenPolicy.mintExtsOK_fuel_bound' depends on axioms: [propext, Quot.sound]
'YieldFarm.TokenPolicy.mintExts_fuel_bound' depends on axioms: [propext, Quot.sound]
'YieldFarm.TokenPolicyRefines.readU16_eq_tlvType_mem_add' depends on axioms: [propext, Quot.sound]
'YieldFarm.TokenPolicyRefines.mintExts_reads_exactly_tlv' depends on axioms: [propext, Classical.choice, Quot.sound]
'YieldFarm.TokenPolicyRefines.mintExts_166_reads_exactly_tlv' depends on axioms: [propext, Classical.choice, Quot.sound]
```

```
$ lake build
Build completed successfully (82 jobs).   # 0 warnings en los módulos nuevos
$ ./scripts/reproduce.sh
exit 0; 102 ok, 0 fallos; hash 00291c9e...a7185 (La suma coincide)
```

## 2. Documentación actual

* `AUDIT.md`: § Política Token-2022 con la tabla de teoremas actualizada y la subsección de cierre
  formal; §12.b marcado **CERRADO** (con detalle de los lemas); §13 alcance de auditoría con la
  lista de teoremas y gaps actualizada (se retira el gap `SolanaM` ↔ `TokenPolicy`).
* `THREAT_MODEL.md` §4: párrafo de demostración formal actualizado (bucle ya refinado) y **plan de
  ampliación futura de whitelist** en 5 pasos (extender `allowedExt`, `isInertConfig`, demostrar
  `mintExtsOK_with_inert_config_accepts`, tests positivos con mints inertes y actualizar censo).
* `AUDIT_PACKAGE.md` (nuevo): paquete de evidencia para el primer contacto con el auditor:
  (a) binario/hash/devnet/toolchain, (b) comandos de re-verificación y resultados esperados,
  (c) teoremas y axiomas, (d) gaps formales conocidos, (e) 18 vectores del THREAT_MODEL,
  (f) decisión de whitelist y justificación con el censo, (g) alcance y fuera de alcance.
* `README.md` actualizado (cierre del bucle, `mintExts_fuel_bound`, `AUDIT_PACKAGE.md`).

## 3. Estado

* `build/yield_farm.so` sin cambios: 20 672 bytes, SHA-256
  `00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185`; `reproduce.sh` exit 0;
  `logs/tests.log` `102 ok, 0 fallos`; `logs/proofs.log` incluye los 5 teoremas nuevos.
* Sin `sorry` en `YieldFarm/` ni `YieldFarm.lean` (comprobado por `reproduce.sh`).

## 4. Pendientes

* Auditar externamente (condición para `scripts/finalize.sh --execute`); el despliegue inmutable
  sigue sin ejecutarse. Resto: rama general de `accrue` y refinamiento bytecode (`lsk prove`), ya
  documentados como gaps esperados en `AUDIT.md` §12 y `AUDIT_PACKAGE.md`.


## 5. Revisión documental pre-auditoría

Se hizo una revisión de consistencia del paquete documental (`DOCUMENT_REVIEW.md`): hash
`00291c9e…a7185` en README/AUDIT/AUDIT_PACKAGE/SHA256SUMS, `sha256sum -c` OK, 0 afirmaciones
obsoletas sobre el gap TokenPolicy, los 25 `#print axioms` de `scripts/axioms.lean` cubiertos por la
documentación, ausencia de `sorry`, números del censo coherentes y `--execute` no ejecutado. Sin
inconsistencias bloqueantes.


---

# Ronda: congelación audit-ready (tag audit-1), reproduce --long y borrador de contrato

Fecha: 2026-12-16 (CST).

## 1. Arreglo de `scripts/reproduce.sh`

En dos ejecuciones en segundo plano el script salió con `exit=141` (SIGPIPE) en la línea
`sha256sum --version | head -1` bajo `set -euo pipefail`. Sustituido por
`sha256sum --version | sed -n '1p'`; ahora la ejecución completa devuelve `exit=0`.

## 2. `./scripts/reproduce.sh --long` sobre el estado congelado (salida real)

```
$ ./scripts/reproduce.sh --long
...
  total~u64::MAX         depósito 32103/48511  retiro 19529/33164  claim 25156/25156  salida 10019/10019  harvest 23349/23349  | pico accW 336286857521793474 total 9223372036854775806 paid 16314042777671161770
ok    fuzz: la ejecución estructurada coincide con el modelo y las invariantes tras cada paso (0 fallos en 1000000 pasos)

102 ok, 0 fallos
OK: binario, teoremas y pruebas reproducidos.
exit=0
```

Log completo en `logs/reproduce-long-audit1.log`; logs actualizados `logs/fuzz-100000-seed1.log`,
`logs/fuzz-100000-seed2.log`, `logs/fuzz-1000000-seed7.log`, `logs/tests.log`.
`build/yield_farm.so` sigue con SHA-256
`00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185` (20 672 bytes).

## 3. Congelación para auditoría

* `README.md`: añadido el tag `audit-1`, el SHA-256 del binario y la nota de no modificar código
  hasta la respuesta del auditor (cualquier cambio exige `audit-2`).
* `AUDIT_CONTRACT_SCOPE.md` (nuevo): borrador de alcance/contrato para OtterSec o equivalente:
  objeto (binario/hash/devnet, tag), 7 puntos de alcance, gaps conocidos aceptados como
  limitaciones (`accrue` general, refinamiento bytecode, semántica SPL/Token-2022, modelo
  económico), entregables del auditor, fuera de alcance y condición de no ejecutar `--execute`.
* `MAINNET_CHECKLIST.md` (nuevo): ceremonial de despliegue inmutable (keypair nuevo de mainnet,
  rent, `finalize.sh --execute`, verificación con `solana program show`/`dump`/`sha256sum`, sin
  authority y acta final); marcado como prohibido hasta cerrar la auditoría.
* `AUDIT_PACKAGE.md`: apunta a `AUDIT_CONTRACT_SCOPE.md` y `MAINNET_CHECKLIST.md`.
* Tag creado y publicado: `audit-1` sobre este commit. No se toca código tras el tag.


---

# Ronda: endurecimiento de la congelación (audit-2), guard AUDIT_CLEARED, verificación de tag/árbol y contrato completo

Fecha: 2026-12-16 (CST). Esta ronda sustituye la congelación `audit-1` por `audit-2` tras los
cambios técnicos/documentales pedidos; cualquier cambio posterior exige `audit-3`.

## 1. Cambios realizados

* **Guard técnico en `scripts/finalize.sh`:** `--execute` falla si no existe `AUDIT_CLEARED` en la
  raíz (comprobado: `./scripts/finalize.sh --execute` devuelve rc=1 con el mensaje de auditoría no
  cerrada). `--dry-run` sigue funcionando. `bash -n` OK.
* **CI de congelación `.github/workflows/freeze.yml`:** en cada push a `main` exige que `HEAD`
  sea exactamente el último tag `audit-*` ancestral (mismo commit y mismo árbol); si no, falla.
  Un cambio futuro debe publicarse con un tag `audit-N` en el mismo commit.
* **`AUDIT_CONTRACT_SCOPE.md`:** añadidas las secciones que faltaban:
  1.1 verificación de tag/árbol (`git verify-tag`, `git rev-parse audit-N^{commit, tree}`, archive tar,
  `reproduce.sh --long`), con anclas de `audit-1`; 1.2 aclaración de que devnet es entorno de
  pruebas con authority activa y el objeto auditado es el binario/código de `audit-2`; 4.1 criterio
  de cierre (informe sin críticos/altos abiertos, corrección+re-auditoría si los hay, aceptación
  escrita de gaps, go y sólo entonces `AUDIT_CLEARED`).
* **`README.md`:** congelación actualizada a `audit-2`, anclas de `audit-1` (tag object, commit,
  árbol, tar), instrucciones de verificación de `audit-2`, y nuevos archivos en el árbol.
* **`AUDIT_CONTACT_LOG.md`:** registro de envío/respuesta; estado real **preparado, no enviado**
  (el agente no tiene buzón de correo; el envío lo hace el titular). Incluye qué enviar y qué
  registrar al recibir respuesta.
* **`MAINNET_CHECKLIST.md`:** referencias actualizadas a `audit-2`.
* El tag `audit-1` ya estaba firmado GPG (`git verify-tag audit-1`: firma correcta, clave
  `24E8C29A7E978F0EA73CF72DA346CE966D59115D`, ya subida a GitHub como `A346CE966D59115D`). El
  tag `audit-2` se crea firmado con la misma clave.

## 2. `./scripts/reproduce.sh --long` sobre el estado congelado `audit-2` (salida real)

```
ok    fuzz: la ejecución estructurada coincide con el modelo y las invariantes tras cada paso (0 fallos en 1000000 pasos)

102 ok, 0 fallos
OK: binario, teoremas y pruebas reproducidos.
exit=0
```

Log completo en `logs/reproduce-long-audit2.log`; logs de fuzz/tests regenerados.
`logs/sha256.log` mantiene el binario 20 672 bytes
`00291c9e4db2814942ae40961a8658301fe62ec3e5a082880ab96e06af5a7185` (`La suma coincide`).

## 3. Congelación

* Commit congelado y tag firmado `audit-2` (los hashes exactos de commit, árbol, tag object y
  archivo tar/tgz están en el mensaje firmado del tag y en el acta de la ronda en Escritorio).
* `audit-1` queda como archivo histórico; `audit-2` incluye el guard `AUDIT_CLEARED`, el CI de
  congelación y la documentación completa.
* `finalize.sh --execute` sigue sin ejecutarse; mainnet sin desplegar. El despliegue queda
  bloqueado por auditoría externa hasta que exista `AUDIT_CLEARED` tras el go del auditor.
