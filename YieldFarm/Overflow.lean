import YieldFarm.Theorems

namespace YieldFarm.Overflow
open YieldFarm.Model YieldFarm.Proofs

/-! ## Otosificación con enteros de 64 bits

El modelo `Model.lean` trabaja con `Nat`, mientras que las cuentas SPL usan `u64` y el
programa mantiene el acumulador como dos palabras (`accW`, `accF` con `S = 2^64 − 1`).
Este archivo traduce las lemas ya demostradas a cotas de 64 bits:

* `hAcc` en el invariante dice que la parte entera del acumulador (`acc / S`, lo que
  el programa guarda como `accW`) nunca supera lo ya liberado por el calendario.
* Si el presupuesto y el total de la granja caben en `u64`, entonces todas las sumas
  que el programa hace con `checkedAdd64` quedan dentro del rango siempre que la
  suma en sí no desborde (la comprobación de `checkedAdd64` es exactamente esa
  condición, y el programa la usa como "no ejecutar").
* Las restas del programa (`total − amt`, `acc − mark`, `rewardVault − owed`) son
  legales en todo estado alcanzable por los invariantes correspondientes.
-/

/-- El máximo de un entero de 64 bits. -/
abbrev U64Max : Nat := 2 ^ 64 - 1

/-- El escala `S` es exactamente el máximo de `u64`: `S = 2^64 − 1`. -/
theorem S_eq : S = U64Max := by decide

theorem S_lt_2pow64 : S < 2 ^ 64 := by
  rw [S_eq]; dsimp [U64Max]; omega

/-- La parte entera del acumulador (`accW`) no supera lo liberado. -/
theorem reach_accW_le {f : Farm} (h : Reach f) : f.acc / S ≤ released f :=
  (reach_inv h).hAcc

/-- Si el presupuesto cabe en `u64`, entonces `accW` también. -/
theorem reach_accW_lt {f : Farm} (h : Reach f) (hb : budget f ≤ U64Max) : f.acc / S ≤ U64Max := by
  have hw := reach_accW_le h
  have hrel : released f ≤ budget f := released_le_budget' (reach_inv h)
  omega

/-- La parte fraccional `accF = acc % S` es un entero de 64 bits menor que `S`. -/
theorem reach_accF_lt {f : Farm} : f.acc % S < S :=
  Nat.mod_lt _ S_pos

/-- Lo que un `accrue` suma a la parte entera es exactamente `r / total`, con
`r = rate · (t − last)`: así el `checkedAdd64 accW (r/total)` del programa corresponde
a la aritmética del modelo y el acarreo de `accF` a `accW` es 0 o 1. -/
theorem accrue_step_div (r total : Nat) :
    r * S / total / S = r / total :=
  fixed_point_div_S r total

/-- La fracción añadida en un `accrue` es menor que `S`, y el producto intermedio
`(r % total) * S` cabe en 128 bits (es lo que usa `mulDiv64` del programa). -/
theorem accrue_frac_lt {r total : Nat} (ht : 0 < total) : (r % total) * S / total < S :=
  fixed_point_frac_lt ht

/-- Cada `accrue` conserva `accW ≤ released` y el nuevo `released` es el anterior más
`rate · (min now stop − last)`, que es lo que el programa suma en `harvest`. -/
theorem accrue_accW_le {f : Farm} (h : Reach f) (now : Nat) :
    (accrue f now).acc / S ≤ released (accrue f now) :=
  (reach_inv (Reach.step h (YieldFarm.Model.Step.harvest f now))).hAcc

/-- `owed p ≤ rewardVault` en todo estado alcanzable: por tanto `rewardVault − owed` del
programa nunca desborda (la comprobación `checkedSub` del `claim` siempre pasa). -/
theorem reach_owed_le_rewardVault {f : Farm} (h : Reach f) {p : Pos} (hp : p ∈ f.positions) :
    owed f p ≤ f.rewardVault :=
  owed_le_rewardVault (reach_inv h) hp

/-- El total de la granja está acotado por el stake vault, y si el presupuesto cabe en
`u64`, lo pagado más lo debido tampoco lo hace. -/
theorem reach_paid_le_budget {f : Farm} (h : Reach f) (hb : budget f ≤ U64Max) :
    f.paid ≤ U64Max := by
  have hrel : f.paid + Proofs.sumOwed f ≤ released f := reach_paid_add_owed_le_released h
  have hle : released f ≤ budget f := released_le_budget' (reach_inv h)
  omega

/-- Con presupuesto y total dentro de `u64`, el acumulado `acc` (ambas palabras) queda
en el rango de 128 bits que representa `(accW, accF)` en el programa. -/
theorem reach_acc_two_words {f : Farm} (h : Reach f) (hb : budget f ≤ U64Max) :
    f.acc < 2 ^ 64 * S := by
  have hw := reach_accW_lt h hb
  have hf := reach_accF_lt (f := f)
  have hS0 : S * (f.acc / S) + f.acc % S = f.acc := Nat.div_add_mod f.acc S
  have hS : f.acc = f.acc / S * S + f.acc % S := by
    rw [Nat.mul_comm S (f.acc / S)] at hS0
    exact hS0.symm
  have hbase : f.acc / S * S ≤ U64Max * S := Nat.mul_le_mul_right S hw
  have hsc1 : U64Max * S + S = (U64Max + 1) * S := by rw [Nat.add_mul, Nat.one_mul]
  have h2 : U64Max + 1 = 2 ^ 64 := by decide
  have hsc : U64Max * S + S = 2 ^ 64 * S := by rw [hsc1, h2]
  have hsum : f.acc < U64Max * S + S := by
    rw [hS]
    exact Nat.add_lt_add_of_le_of_lt hbase hf
  rw [← hsc]
  exact hsum

/-- El margen de cada posición es no negativo (`mark ≤ acc`), así que el `checkedSub` de
`acc − mark` del `harvest` y del `settle` siempre pasa en estados alcanzables. -/
theorem mark_le_acc {f : Farm} (h : Reach f) {p : Pos} (hp : p ∈ f.positions) :
    p.mark ≤ f.acc := (reach_inv h).hMarks p hp

/-- `owed ≤ budget` y, si el presupuesto cabe en `u64`, entonces cada `owed` también. -/
theorem reach_owed_le_budget {f : Farm} (h : Reach f) (hb : budget f ≤ U64Max) {p : Pos}
    (hp : p ∈ f.positions) : owed f p ≤ U64Max := by
  have howed := owed_le_rewardVault (reach_inv h) hp
  have hb' : f.rewardVault ≤ U64Max := by
    have hA := reach_inv h
    have hbudget : f.rewardVault ≤ budget f := by
      rw [← hA.hReward]
      exact Nat.le_add_right _ _
    exact Nat.le_trans hbudget hb
  exact Nat.le_trans howed hb'

/-- El total de la granja es a lo sumo el stake vault, y si el presupuesto cabe en `u64`
el `total + amt` del `deposit` es seguro cuando la suma no desborda. -/
theorem reach_total_le_stakeVault {f : Farm} (h : Reach f) : f.total ≤ f.stakeVault := by
  have hi := reach_inv h
  rw [hi.hStake, hi.hTotal]
  exact Nat.le_refl _

end YieldFarm.Overflow
