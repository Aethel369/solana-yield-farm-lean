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
