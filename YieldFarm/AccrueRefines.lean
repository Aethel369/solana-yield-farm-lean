import YieldFarm.Program
import YieldFarm.Model

/-!
# Refinamiento parcial de `accrue`: intento en Lean

Se intenta relacionar `YieldFarm.accrue` (la función monádica de `Program.lean`, que lee la granja
de memoria) con la función pura `YieldFarm.accrue` de `Model.lean` (sobre `Nat`).

Resultado de este intento: se demuestran las dos **ramas tempranas** (`t ≤ last` y `total = 0`),
donde la función pura y la del programa coinciden trivialmente (no se toca el contador y no se
calcula `r`). La rama general (con `checkedMul64`, `mulDiv64`, `checkedAdd64`, acarreo de dos
palabras) queda sin demostrar aquí: relacionarla con `Model.accrue` exige:
1. desenrollar la mónada y los `if` del programa (Kit tiene lemas `load64_ok`, `checkedMul64_ok`,
   `mulDiv64_ok`, `checkedAdd64_ok`),
2. demostrar que el par `(accF', accW')` representa `f.acc + ⌊r·S/total⌋` (la propiedad
   `fixed_point_step` de `Theorems.lean` da la aritmética, pero no está enunciada como igualdad de
   la tripleta del programa),
3. y, para el binario, `lsk prove`/`refine_auto`: `Spec/AUTO.md` de lean-solana-kit v0.2.0 lista
   `checkedMul64` y los bucles distintos de account-walk/div/zero como fuera de su alcance, así que
   `lsk prove` daría `bytecode: NOT PROVEN` para un programa que aísle `accrue`.
Por eso el hueco bytecode ↔ fuente y el refinamiento completo siguen abiertos; lo que sigue es
una prueba real de las ramas que sí se pueden cerrar sin aritmética de 128 bits.
-/

namespace YieldFarm.Refines

open LeanSVM Kit

/-- Si `t = min now endSlot ≤ last`, `Program.accrue` devuelve `(last, accF, accW)` sin cambiar
el estado, igual que la rama `t ≤ f.last` de `Model.accrue`.

Los offset de los campos (`fRate = 80`, `fEnd = 96`, `fLast = 112`, `fAcc = 120`, `fAccW = 128`,
`fTotal = 136`) se escriben como numerales en las hipótesis para que coincidan sintácticamente
con las lecturas que deja `unfold YieldFarm.accrue`; `simp only [fRate, ...]` normaliza el
objetivo. -/
theorem accrue_early_le_last
    (d : Ptr) (now : UInt64) (s : SvmState) (rate endSlot last accF accW total : UInt64)
    (hRate : s.readU64 (d + 80) = rate)
    (hEnd : s.readU64 (d + 96) = endSlot)
    (hLast : s.readU64 (d + 112) = last)
    (hAccF : s.readU64 (d + 120) = accF)
    (hAccW : s.readU64 (d + 128) = accW)
    (hTotal : s.readU64 (d + 136) = total)
    (hle : (if now < endSlot then now else endSlot) ≤ last) :
    YieldFarm.accrue d now s = .ok (last, accF, accW) s := by
  unfold YieldFarm.accrue
  simp only [YieldFarm.fRate, YieldFarm.fEnd, YieldFarm.fLast, YieldFarm.fAcc,
    YieldFarm.fAccW, YieldFarm.fTotal]
  simp only [loadU64, rawLoadU64_apply, bind_apply]
  rw [hRate, hEnd, hLast, hAccF, hAccW, hTotal]
  rw [ite_eq_left hle]
  rfl

/-- Si `t = min now endSlot > last` y `total = 0`, `Program.accrue` devuelve `(t, accF, accW)`
sin cambiar el estado: sólo avanza `last`, como en `Model.accrue` (`acc` no cambia). -/
theorem accrue_empty_total
    (d : Ptr) (now : UInt64) (s : SvmState) (rate endSlot last accF accW total : UInt64)
    (hRate : s.readU64 (d + 80) = rate)
    (hEnd : s.readU64 (d + 96) = endSlot)
    (hLast : s.readU64 (d + 112) = last)
    (hAccF : s.readU64 (d + 120) = accF)
    (hAccW : s.readU64 (d + 128) = accW)
    (hTotal : s.readU64 (d + 136) = total)
    (hgt : ¬ ((if now < endSlot then now else endSlot) ≤ last))
    (hzero : total = 0) :
    YieldFarm.accrue d now s =
      .ok ((if now < endSlot then now else endSlot), accF, accW) s := by
  unfold YieldFarm.accrue
  simp only [YieldFarm.fRate, YieldFarm.fEnd, YieldFarm.fLast, YieldFarm.fAcc,
    YieldFarm.fAccW, YieldFarm.fTotal]
  simp only [loadU64, rawLoadU64_apply, bind_apply]
  rw [hRate, hEnd, hLast, hAccF, hAccW, hTotal]
  have hbeq : (total == 0) = true := by simp [hzero]
  rw [ite_eq_right hgt, ite_eq_left hbeq]
  rfl

end YieldFarm.Refines
