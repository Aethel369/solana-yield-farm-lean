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
