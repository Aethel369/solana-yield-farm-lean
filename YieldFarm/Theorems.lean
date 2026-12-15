import YieldFarm.Model

/-!
# YieldFarm.Theorems: qué se demuestra de la granja

Teoremas sobre `YieldFarm.Model`, que es la contabilidad que ejecuta `YieldFarm/Program.lean`. Los
nombres en negrita son los teoremas principales.

## Listas y aritmética

* `get?_setAt`, `lsum_setAt`, `get?_isSome_iff`: la lista de posiciones se comporta como un array.
* `div_bounds`: `⌊x/d⌋·d ≤ x < (⌊x/d⌋+1)·d`.
* `fixed_point_step`, `fixed_point_frac_lt`: la suma en dos palabras del acumulador del programa es
  exactamente `⌊r·S/total⌋` y la fracción queda canónica (`< S`).
* `earned_split`: lo ganado entre dos acumuladores está acotado por `amount·Δ/S + 1`.
* `earned_mono_amount`: con el mismo `mark`, más stake nunca gana menos.
* `div_add_div_le`: `⌊x/T⌋ + ⌊y/T⌋ ≤ ⌊(x+y)/T⌋`.

## El invariante

`Inv f` dice, de una granja:

* `hTotal`: `total = Σ amount`; `hStake`: el stake vault tiene exactamente `total`.
* `hS0`, `hS1`, `hSpan`: `start ≤ last ≤ stop` y `start < stop`.
* `hRate`: `rate > 0`.
* `hMarks`: toda posición tiene `mark ≤ acc`.
* `hLedger`: `S·(paid + Σrewards) + Σ amount·(acc − mark) ≤ S·released`: lo pagado más lo liquidado más lo
  devengado (sin redondear) nunca supera lo que el calendario ha liberado.
* `hReward`: `rewardVault + paid = budget`: el reward vault contiene todo lo no pagado.

De ahí:

* **`paid_add_owed_le_released`**: `paid + Σ owed ≤ released`.
* **`reach_rewards_bounded`**: en todo estado alcanzable, `paid + Σ owed ≤ budget = rate·(stop−start)`:
  nunca se puede deber ni cobrar más que el presupuesto.
* **`reach_solvent_rewards`**: `Σ owed ≤ rewardVault`: el reward vault cubre todo lo debido.
* **`reach_solvent_stake`**: `Σ amount ≤ stakeVault` (de hecho son iguales).
* **`reach_inv`**: todo estado alcanzable cumple `Inv`; los casos son `inv_deposit`, `inv_withdraw`,
  `inv_accrue` (para `Harvest`), `inv_claim`, `inv_emergencyExit`, `inv_openPosition` y la apertura
  (`openFarm`): cada instrucción, con cualquier parámetro y en cualquier slot, conserva `Inv`.
  `inv_claim` exige `owed ≤ rewardVault` (que sale de `owed_le_rewardVault`) para poder ejecutarse.

## Propiedades de las instrucciones

* **`withdraw_succeeds`**: en un estado alcanzable, `Withdraw amt` con `amt ≤ stake` siempre tiene éxito.
* **`withdraw_settles`**: el stake y el total bajan exactamente `amt`; `mark := acc` y las recompensas
  ganadas quedan en `rewards` (no se pierden por retirar).
* **`claim_twice_second_zero`**: reclamar dos veces en el mismo slot paga `due` y después `0`.
* **`exit_always_succeeds`**: `EmergencyExit` tiene éxito para todo índice válido, sin mirar recompensas.
* **`exit_pays_stake`**: devuelve exactamente el stake, lo deja a cero, y deja `acc`, `last` y `paid`
  iguales (y `rewards` de la posición intactos): no depende de la lógica de recompensas.
* **`params_immutable`**: ninguna instrucción cambia `rate`, `start`, `stop` (ni, por tanto, `budget`).
* **`harvest_fields`**, **`accrue_acc_ge`**, **`accrue_idem`**: `Harvest` no mueve stake, pagos ni vaults;
  `acc` sólo sube; dos `Harvest` en el mismo slot equivalen a uno.
* **`earned_split`**, `earned_mono_amount`, `earned_mono_acc`: lo ganado en un tramo está acotado por
  `amount·Δ/S + 1` (proporcional al stake, redondeado hacia abajo y a favor del vault), y es monótono en
  `amount` y en `acc`.
-/

namespace YieldFarm.Proofs

open YieldFarm.Model

/-! ## Listas -/

section Lists

variable {α : Type}

@[simp] theorem lsum_nil (g : α → Nat) : lsum g [] = 0 := rfl

theorem lsum_cons (g : α → Nat) (a : α) (l : List α) : lsum g (a :: l) = g a + lsum g l := rfl

theorem lsum_append (g : α → Nat) : ∀ (l₁ l₂ : List α), lsum g (l₁ ++ l₂) = lsum g l₁ + lsum g l₂
  | [], _ => by simp [lsum]
  | a :: l₁, l₂ => by simp [lsum, lsum_append g l₁ l₂]; omega

theorem lsum_add (g h : α → Nat) : ∀ (l : List α),
    lsum (fun x => g x + h x) l = lsum g l + lsum h l
  | [] => rfl
  | a :: l => by simp only [lsum, lsum_add g h l]; omega

theorem lsum_le_lsum (g h : α → Nat) : ∀ (l : List α), (∀ x ∈ l, g x ≤ h x) →
    lsum g l ≤ lsum h l
  | [], _ => by simp [lsum]
  | a :: l, H => by
      simp only [lsum]
      have h1 := H a (List.mem_cons_self ..)
      have h2 := lsum_le_lsum g h l (fun x hx => H x (List.mem_cons_of_mem a hx))
      omega

theorem get?_append_left : ∀ (l₁ : List α) (l₂ : List α) (i : Nat), i < l₁.length → get? (l₁ ++ l₂) i = get? l₁ i
  | [], _, _, h => by simp at h
  | _ :: _, _, 0, _ => rfl
  | _ :: l₁, l₂, i + 1, h => get?_append_left l₁ l₂ i (by simp at h; omega)

theorem get?_append_right : ∀ (l₁ : List α) (l₂ : List α) (i : Nat),
    get? (l₁ ++ l₂) (l₁.length + i) = get? l₂ i
  | [], _, i => by simp
  | a :: l₁, l₂, i => by
      simp only [List.length_cons, Nat.add_assoc, Nat.add_comm 1 i]
      exact get?_append_right l₁ l₂ i

theorem get?_length_append : ∀ (l₁ : List α) (x : α), get? (l₁ ++ [x]) l₁.length = some x
  | [], _ => rfl
  | _ :: l₁, x => get?_length_append l₁ x

theorem get?_mem : ∀ {l : List α} {i : Nat} {x : α}, get? l i = some x → x ∈ l
  | [], _, _, h => by simp [get?] at h
  | a :: _, 0, _, h => by
      simp only [get?] at h
      cases h
      exact List.mem_cons_self ..
  | _ :: l, i + 1, _, h => List.mem_cons_of_mem _ (get?_mem h)

theorem get?_isSome_iff : ∀ {l : List α} {i : Nat}, (get? l i).isSome ↔ i < l.length
  | [], i => by cases i <;> simp [get?]
  | _ :: _, 0 => by simp [get?]
  | _ :: l, i + 1 => by
      show (get? l i).isSome ↔ (i + 1 < l.length + 1)
      rw [get?_isSome_iff (l := l) (i := i)]; omega

theorem setAt_length : ∀ (l : List α) (i : Nat) (x : α), (setAt l i x).length = l.length
  | [], _, _ => rfl
  | _ :: _, 0, _ => rfl
  | _ :: l, i + 1, x => by simp [setAt, setAt_length l i x]

theorem get?_setAt : ∀ (l : List α) (i j : Nat) (x : α), j < l.length →
    get? (setAt l i x) j = if i = j then some x else get? l j
  | [], _, _, _, h => by simp at h
  | _ :: _, 0, 0, _, _ => by simp [setAt, get?]
  | _ :: _, 0, j + 1, _, _ => by simp [setAt, get?]
  | _ :: _, i + 1, 0, _, _ => by simp [setAt, get?]
  | _ :: l, i + 1, j + 1, x, h => by
      have hlt : j < l.length := by simp at h; omega
      show get? (setAt l i x) j = if i + 1 = j + 1 then some x else get? l j
      rw [get?_setAt l i j x hlt]
      by_cases hij : i = j <;> simp [hij]

theorem g_le_lsum (g : α → Nat) : ∀ (l : List α) (x : α), x ∈ l → g x ≤ lsum g l
  | [], _, h => by simp at h
  | a :: l, x, h => by
      simp only [lsum]
      rcases List.mem_cons.mp h with rfl | hx
      · omega
      · have := g_le_lsum g l x hx; omega

theorem lsum_setAt (g : α → Nat) : ∀ (l : List α) (i : Nat) (x old : α), get? l i = some old →
    lsum g (setAt l i x) = lsum g l - g old + g x
  | [], _, _, _, h => by simp [get?] at h
  | a :: l, 0, x, old, h => by
      have h' : a = old := Option.some.inj h
      subst h'
      simp only [setAt, lsum]
      omega
  | a :: l, i + 1, x, old, h => by
      simp only [setAt, lsum]
      rw [lsum_setAt g l i x old h]
      have hle := g_le_lsum g l old (get?_mem h)
      omega

end Lists

/-! ## Aritmética del redondeo -/

/-- `⌊x/d⌋ · d ≤ x < (⌊x/d⌋ + 1) · d` -/
theorem div_bounds {x d : Nat} (hd : 0 < d) : (x / d) * d ≤ x ∧ x < (x / d + 1) * d := by
  have h2 : d * (x / d) + x % d = x := Nat.div_add_mod x d
  have h3 : x % d < d := Nat.mod_lt x hd
  have hc : d * (x / d) = (x / d) * d := Nat.mul_comm _ _
  constructor
  · omega
  · rw [Nat.add_mul, Nat.one_mul]; omega

theorem div_add_div_le (x y d : Nat) (hd : 0 < d) : x / d + y / d ≤ (x + y) / d := by
  rw [Nat.le_div_iff_mul_le hd, Nat.add_mul]
  have hx := (div_bounds (x := x) hd).1
  have hy := (div_bounds (x := y) hd).1
  have hx' : (x / d) * d = d * (x / d) := Nat.mul_comm _ _
  have hy' : (y / d) * d = d * (y / d) := Nat.mul_comm _ _
  omega

theorem mul_lsum (c : Nat) (g : α → Nat) : ∀ (l : List α), c * lsum g l = lsum (fun x => c * g x) l
  | [] => rfl
  | a :: l => by simp only [lsum, Nat.mul_add, mul_lsum c g l]

/-- Dos posiciones con el mismo `mark`: la que más stake tiene gana al menos tanto. -/
theorem earned_mono_amount {acc mark a b : Nat} (h : a ≤ b) :
    earned acc ⟨a, mark, 0⟩ ≤ earned acc ⟨b, mark, 0⟩ := by
  simp only [earned]
  exact Nat.div_le_div_right (Nat.mul_le_mul_right _ h)

/-- Lo ganado entre dos acumuladores: `earned acc' − earned acc ≤ amount·(acc'−acc)/S + 1`. -/
theorem earned_split {a acc acc' mark : Nat} (hm : mark ≤ acc) (ha : acc ≤ acc') :
    earned acc' ⟨a, mark, 0⟩ - earned acc ⟨a, mark, 0⟩ ≤ a * (acc' - acc) / S + 1 := by
  simp only [earned]
  have h1 : acc' - mark = (acc - mark) + (acc' - acc) := by omega
  rw [h1, Nat.mul_add]
  have hS : 0 < S := S_pos
  have hx := div_bounds (x := a * (acc - mark)) hS
  have hy := div_bounds (x := a * (acc' - acc)) hS
  rw [Nat.add_mul, Nat.one_mul] at hx hy
  have hmono : a * (acc - mark) / S ≤ (a * (acc - mark) + a * (acc' - acc)) / S :=
    Nat.div_le_div_right (Nat.le_add_right _ _)
  have hq : (a * (acc - mark) / S + a * (acc' - acc) / S + 2) * S
      = a * (acc - mark) / S * S + a * (acc' - acc) / S * S + (S + S) := by
    rw [Nat.add_mul, Nat.add_mul, Nat.mul_comm 2 S, Nat.mul_two]
  have hlt : a * (acc - mark) + a * (acc' - acc) <
      (a * (acc - mark) / S + a * (acc' - acc) / S + 2) * S := by
    rw [hq]; omega
  have hd := (Nat.div_lt_iff_lt_mul hS).2 hlt
  omega

/-- `⌊(a + b)/S⌋ ≤ ⌊a/S⌋ + ⌊b/S⌋ + 1`. -/
theorem div_add_le (a b : Nat) : (a + b) / S ≤ a / S + b / S + 1 := by
  have hS := S_pos
  have ha := (div_bounds (x := a) hS).2
  have hb := (div_bounds (x := b) hS).2
  have hE : (a / S + 1) * S + (b / S + 1) * S = (a / S + b / S + 2) * S := by
    simp only [Nat.add_mul, Nat.one_mul]
    omega
  have hlt : a + b < (a / S + b / S + 2) * S := by omega
  have := (Nat.div_lt_iff_lt_mul hS).2 hlt
  omega

/-- `⌊⌊x / total⌋ / S⌋ = ⌊x / (total · S)⌋`; en particular `⌊⌊r·S / total⌋ / S⌋ = ⌊r / total⌋`: la parte entera
de lo que se suma a `acc` en un `accrue` es `r / total`. -/
theorem div_div_eq (x total : Nat) : x / total / S = x / (total * S) := Nat.div_div_eq_div_mul x total S

theorem fixed_point_div_S (r total : Nat) : r * S / total / S = r / total := by
  rw [div_div_eq]; exact Nat.mul_div_mul_right r total S_pos

/-- La suma en dos palabras (`accrue` del programa) es exactamente `⌊r·S/total⌋`: con
`f = (r % total)·S / total`, la fracción nueva es `(accF + f) % S` y el acarreo `(accF + f) / S` (0 o 1). -/
theorem fixed_point_step {accW accF r total : Nat} (ht : 0 < total) :
    (accW * S + accF) + r * S / total
      = (accW + r / total + (accF + (r % total) * S / total) / S) * S
        + (accF + (r % total) * S / total) % S := by
  have hdm : total * (r / total) + r % total = r := Nat.div_add_mod r total
  have h1 : r * S = (r % total) * S + total * ((r / total) * S) := by
    conv => lhs; rw [← hdm]
    rw [Nat.add_mul, Nat.mul_assoc total (r / total) S]
    exact Nat.add_comm _ _
  rw [h1, Nat.add_mul_div_left _ _ ht]
  have hK := Nat.div_add_mod (accF + (r % total) * S / total) S
  rw [Nat.mul_comm S] at hK
  rw [Nat.add_mul, Nat.add_mul]
  omega

/-- La fracción que produce la suma en dos palabras es menor que `S` (canónica). -/
theorem fixed_point_frac_lt {r total : Nat} (ht : 0 < total) : (r % total) * S / total < S := by
  have h := Nat.mod_lt r ht
  have h2 : (r % total) * S / total ≤ (total - 1) * S / total :=
    Nat.div_le_div_right (Nat.mul_le_mul_right S (by omega))
  have h3 : (total - 1) * S < total * S := Nat.mul_lt_mul_of_pos_right (by omega) S_pos
  have h4 : (total - 1) * S / total < S := by
    rw [Nat.div_lt_iff_lt_mul ht]
    rw [← Nat.mul_comm total S]; exact h3
  omega

/-! ## El invariante -/

/-- Lo que la granja debe, en total, en su estado actual. -/
def sumOwed (f : Farm) : Nat := lsum (owed f) f.positions

theorem sumOwed_eq (f : Farm) :
    sumOwed f = sumRew f.positions + lsum (earned f.acc) f.positions :=
  lsum_add (fun p : Pos => p.rewards) (fun p : Pos => earned f.acc p) f.positions

structure Inv (f : Farm) : Prop where
  hTotal : f.total = sumAmt f.positions
  hStake : f.stakeVault = f.total
  hS0 : f.start ≤ f.last
  hS1 : f.last ≤ f.stop
  hSpan : f.start < f.stop
  hRate : 0 < f.rate
  hMarks : ∀ p ∈ f.positions, p.mark ≤ f.acc
  hLedger : S * (f.paid + sumRew f.positions) + sumW f.acc f.positions ≤ S * released f
  hReward : f.rewardVault + f.paid = budget f
  /-- La parte entera del acumulador (`acc / S`, lo que el programa guarda como `accW`) nunca supera lo
  ya liberado por el calendario: es lo que garantiza que `accW + r / total` quepa en `u64`. -/
  hAcc : f.acc / S ≤ released f

theorem released_le_budget {f : Farm} (h1 : f.last ≤ f.stop) : released f ≤ budget f := by
  simp only [released, budget]
  exact Nat.mul_le_mul_left f.rate (by omega)

/-- De `hLedger` sale la propiedad que de verdad importa: lo pagado más lo debido no supera lo liberado. -/
theorem paid_add_owed_le_released {f : Farm} (h : Inv f) :
    f.paid + sumOwed f ≤ released f := by
  have hS := S_pos
  have hled := h.hLedger
  have h1 : S * (f.paid + sumOwed f) ≤ S * released f := by
    rw [sumOwed_eq]
    have he : S * (f.paid + (sumRew f.positions + lsum (earned f.acc) f.positions))
        = S * (f.paid + sumRew f.positions) + S * lsum (earned f.acc) f.positions := by
      rw [← Nat.add_assoc f.paid, Nat.mul_add]
    rw [he]
    have hA : S * lsum (earned f.acc) f.positions ≤ sumW f.acc f.positions := by
      rw [mul_lsum]
      unfold sumW
      apply lsum_le_lsum
      intro p hp
      have hm := h.hMarks p hp
      have hdb := (div_bounds (x := p.amount * (f.acc - p.mark)) hS).1
      show S * (p.amount * (f.acc - p.mark) / S) ≤ p.amount * (f.acc - p.mark)
      rw [Nat.mul_comm]; exact hdb
    omega
  exact Nat.le_of_mul_le_mul_left h1 hS

/-! ## Actualizar el calendario conserva el invariante -/

theorem sumAmt_append (l : List Pos) (x : Pos) : sumAmt (l ++ [x]) = sumAmt l + x.amount := by
  simp [sumAmt, lsum_append, lsum]

theorem sumRew_append (l : List Pos) (x : Pos) : sumRew (l ++ [x]) = sumRew l + x.rewards := by
  simp [sumRew, lsum_append, lsum]

theorem sumW_append (acc : Nat) (l : List Pos) (x : Pos) :
    sumW acc (l ++ [x]) = sumW acc l + x.amount * (acc - x.mark) := by
  simp [sumW, lsum_append, lsum]

theorem sumW_shift (l : List Pos) (acc acc' : Nat) (hle : acc ≤ acc') (hm : ∀ p ∈ l, p.mark ≤ acc) :
    sumW acc' l = sumW acc l + sumAmt l * (acc' - acc) := by
  induction l with
  | nil => simp [sumW, sumAmt, lsum]
  | cons a l ih =>
      have ha : a.mark ≤ acc := hm a (List.mem_cons_self ..)
      have hm' : ∀ p ∈ l, p.mark ≤ acc := fun p hp => hm p (List.mem_cons_of_mem a hp)
      have h1 : acc' - a.mark = (acc - a.mark) + (acc' - acc) := by omega
      have hI := ih hm'
      simp only [sumW, sumAmt, lsum] at hI ⊢
      rw [h1, Nat.mul_add, hI, Nat.add_mul]
      omega

theorem released_step {f : Farm} {t : Nat} (h0 : f.start ≤ f.last) (h1 : f.last ≤ t) :
    f.rate * (t - f.start) = f.rate * (f.last - f.start) + f.rate * (t - f.last) := by
  rw [← Nat.mul_add]; congr 1; omega

theorem min_stop_le (f : Farm) (now : Nat) : min now f.stop ≤ f.stop := Nat.min_le_right _ _

theorem inv_accrue {f : Farm} (h : Inv f) (now : Nat) : Inv (accrue f now) := by
  unfold accrue
  dsimp only
  by_cases hle : min now f.stop ≤ f.last
  · rw [ite_eq_left hle, ite_eq_left hle]; exact h
  · rw [ite_eq_right hle, ite_eq_right hle]
    have hlt : f.last < min now f.stop := by omega
    by_cases hz : f.total = 0
    · rw [ite_eq_left hz]
      have hled := h.hLedger
      have hS0' : f.start ≤ min now f.stop := Nat.le_trans h.hS0 (Nat.le_of_lt hlt)
      have hmono : released f ≤ f.rate * (min now f.stop - f.start) :=
        Nat.mul_le_mul_left _ (Nat.sub_le_sub_right (Nat.le_of_lt hlt) f.start)
      refine ⟨h.hTotal, h.hStake, hS0', min_stop_le f now, h.hSpan, h.hRate,
        fun p hp => h.hMarks p hp, ?_, h.hReward, Nat.le_trans h.hAcc hmono⟩
      exact Nat.le_trans hled (Nat.mul_le_mul_left S hmono)
    · rw [ite_eq_right hz]
      have htpos : 0 < f.total := Nat.pos_of_ne_zero hz
      have hled := h.hLedger
      have hshift := sumW_shift f.positions f.acc
        (f.acc + f.rate * (min now f.stop - f.last) * S / f.total) (Nat.le_add_right _ _) h.hMarks
      have hD : f.acc + f.rate * (min now f.stop - f.last) * S / f.total - f.acc
          = f.rate * (min now f.stop - f.last) * S / f.total := Nat.add_sub_cancel_left _ _
      rw [hD, ← h.hTotal] at hshift
      have hmul : f.total * (f.rate * (min now f.stop - f.last) * S / f.total)
          ≤ S * (f.rate * (min now f.stop - f.last)) := by
        rw [← Nat.mul_comm (f.rate * (min now f.stop - f.last)) S, Nat.mul_comm f.total]
        exact Nat.div_mul_le_self _ _
      have hrel := released_step (f := f) (t := min now f.stop) h.hS0 (Nat.le_of_lt hlt)
      have hS0' : f.start ≤ min now f.stop := Nat.le_trans h.hS0 (Nat.le_of_lt hlt)
      refine ⟨h.hTotal, h.hStake, hS0', min_stop_le f now, h.hSpan, h.hRate,
        fun p hp => Nat.le_trans (h.hMarks p hp) (Nat.le_add_right _ _), ?_, h.hReward, ?_⟩
      · show S * (f.paid + sumRew f.positions) +
          sumW (f.acc + f.rate * (min now f.stop - f.last) * S / f.total) f.positions
          ≤ S * (f.rate * (min now f.stop - f.start))
        rw [hshift, hrel]
        have hr2 : S * (f.rate * (f.last - f.start) + f.rate * (min now f.stop - f.last)) =
            S * released f + S * (f.rate * (min now f.stop - f.last)) := Nat.mul_add _ _ _
        rw [hr2]
        omega
      · -- hAcc: (acc + D) / S ≤ released f + r
        show (f.acc + f.rate * (min now f.stop - f.last) * S / f.total) / S
            ≤ f.rate * (min now f.stop - f.start)
        rw [hrel]
        have hdiv := div_add_le f.acc (f.rate * (min now f.stop - f.last) * S / f.total)
        have hDdiv : f.rate * (min now f.stop - f.last) * S / f.total / S
            = f.rate * (min now f.stop - f.last) / f.total := fixed_point_div_S _ _
        by_cases h1 : f.total = 1
        · have hD : f.rate * (min now f.stop - f.last) * S / f.total
              = f.rate * (min now f.stop - f.last) * S := by rw [h1, Nat.div_one]
          have hgoal : (f.acc + f.rate * (min now f.stop - f.last) * S) / S
              = f.acc / S + f.rate * (min now f.stop - f.last) := by
            rw [Nat.mul_comm (f.rate * (min now f.stop - f.last)) S]
            exact Nat.add_mul_div_left f.acc (f.rate * (min now f.stop - f.last)) S_pos
          rw [hD, hgoal]
          exact Nat.add_le_add_right h.hAcc _
        · have ht2 : 2 ≤ f.total := by omega
          have hrpos : 0 < f.rate * (min now f.stop - f.last) :=
            Nat.mul_pos h.hRate (by omega)
          have hstep : f.rate * (min now f.stop - f.last) / f.total + 1
              ≤ f.rate * (min now f.stop - f.last) := by
            by_cases hq : f.rate * (min now f.stop - f.last) / f.total = 0
            · omega
            · have hle : (f.rate * (min now f.stop - f.last) / f.total) * f.total
                  ≤ f.rate * (min now f.stop - f.last) := Nat.div_mul_le_self _ _
              have h2 : 2 * (f.rate * (min now f.stop - f.last) / f.total)
                  ≤ (f.rate * (min now f.stop - f.last) / f.total) * f.total := by
                have := Nat.mul_le_mul_left (f.rate * (min now f.stop - f.last) / f.total) ht2
                omega
              omega
          have hqk : released f = f.rate * (f.last - f.start) := rfl
          have := h.hAcc
          omega

/-! ## Las instrucciones conservan el invariante -/

theorem mem_setAt : ∀ (l : List Pos) (i : Nat) (x y : Pos), y ∈ setAt l i x → y = x ∨ y ∈ l
  | [], _, _, _, h => by simp [setAt] at h
  | _ :: _, 0, x, y, h => by
      simp only [setAt, List.mem_cons] at h
      rcases h with rfl | h
      · exact Or.inl rfl
      · exact Or.inr (List.mem_cons_of_mem _ h)
  | a :: l, i + 1, x, y, h => by
      simp only [setAt, List.mem_cons] at h
      rcases h with rfl | h
      · exact Or.inr (List.mem_cons_self ..)
      · rcases mem_setAt l i x y h with rfl | h'
        · exact Or.inl rfl
        · exact Or.inr (List.mem_cons_of_mem a h')

theorem earned_mul_S_le {acc : Nat} (p : Pos) :
    S * earned acc p ≤ p.amount * (acc - p.mark) := by
  have hS := S_pos
  have hdb := (div_bounds (x := p.amount * (acc - p.mark)) hS).1
  show S * (p.amount * (acc - p.mark) / S) ≤ p.amount * (acc - p.mark)
  rw [Nat.mul_comm]; exact hdb

theorem inv_deposit {f g : Farm} (h : Inv f) {now i amt : Nat}
    (hdep : deposit f now i amt = some g) : Inv g := by
  simp only [deposit] at hdep
  cases hg : get? (accrue f now).positions i with
  | none => rw [hg] at hdep; simp at hdep
  | some p =>
    rw [hg] at hdep
    simp only [Option.some.injEq] at hdep
    subst hdep
    have hA := inv_accrue h now
    have hpos : get? f.positions i = some p := hg
    have hmem : p ∈ f.positions := get?_mem hpos
    have eS := earned_mul_S_le (acc := (accrue f now).acc) p
    have hpamt : p.amount ≤ sumAmt f.positions := g_le_lsum Pos.amount f.positions p hmem
    have hrew : sumRew (setAt f.positions i { settle (accrue f now).acc p with amount := p.amount + amt })
        = sumRew f.positions - p.rewards + (p.rewards + earned (accrue f now).acc p) :=
      lsum_setAt Pos.rewards f.positions i _ p hpos
    have hamt : sumAmt (setAt f.positions i { settle (accrue f now).acc p with amount := p.amount + amt })
        = sumAmt f.positions - p.amount + (p.amount + amt) :=
      lsum_setAt Pos.amount f.positions i _ p hpos
    have hw : sumW (accrue f now).acc (setAt f.positions i { settle (accrue f now).acc p with amount := p.amount + amt })
        = sumW (accrue f now).acc f.positions - p.amount * ((accrue f now).acc - p.mark)
          + (p.amount + amt) * ((accrue f now).acc - (accrue f now).acc) :=
      lsum_setAt (fun q : Pos => q.amount * ((accrue f now).acc - q.mark)) f.positions i _ p hpos
    refine ⟨?_, ?_, hA.hS0, hA.hS1, hA.hSpan, hA.hRate, ?_, ?_, hA.hReward, hA.hAcc⟩
    · show f.total + amt = sumAmt (setAt f.positions i _)
      rw [hamt]; have := h.hTotal; omega
    · exact congrArg (· + amt) hA.hStake
    · intro q hq
      rcases mem_setAt _ i _ q hq with rfl | hq'
      · exact Nat.le_refl _
      · exact hA.hMarks q hq'
    · have hsumRew : sumRew (setAt f.positions i { settle (accrue f now).acc p with amount := p.amount + amt })
          = sumRew f.positions + earned (accrue f now).acc p := by
        rw [hrew, ← Nat.add_assoc]
        exact congrArg (· + earned (accrue f now).acc p)
          (Nat.sub_add_cancel (g_le_lsum Pos.rewards f.positions p hmem))
      have hsumW : sumW (accrue f now).acc (setAt f.positions i { settle (accrue f now).acc p with amount := p.amount + amt })
          = sumW (accrue f now).acc f.positions - p.amount * ((accrue f now).acc - p.mark) := by
        rw [hw, Nat.sub_self, Nat.mul_zero, Nat.add_zero]
      show S * ((accrue f now).paid + sumRew (setAt f.positions i _))
          + sumW (accrue f now).acc (setAt f.positions i _) ≤ S * released (accrue f now)
      rw [hsumRew, hsumW]
      have hmul : S * ((accrue f now).paid + (sumRew f.positions + earned (accrue f now).acc p))
          = S * ((accrue f now).paid + sumRew f.positions) + S * earned (accrue f now).acc p := by
        rw [← Nat.add_assoc, Nat.mul_add]
      have hle : p.amount * ((accrue f now).acc - p.mark) ≤ sumW (accrue f now).acc f.positions :=
        g_le_lsum (fun q : Pos => q.amount * ((accrue f now).acc - q.mark)) f.positions p hmem
      have hled : S * ((accrue f now).paid + sumRew f.positions)
          + sumW (accrue f now).acc f.positions ≤ S * released (accrue f now) := hA.hLedger
      omega

/-! ## Withdraw -/

theorem inv_withdraw {f g : Farm} (h : Inv f) {now i amt : Nat}
    (hwd : withdraw f now i amt = some g) : Inv g := by
  simp only [withdraw] at hwd
  cases hg : get? (accrue f now).positions i with
  | none => rw [hg] at hwd; simp at hwd
  | some p =>
    rw [hg] at hwd
    dsimp only at hwd
    by_cases hc : amt ≤ p.amount ∧ amt ≤ (accrue f now).total
    · rw [ite_eq_left hc] at hwd
      simp only [Option.some.injEq] at hwd
      subst hwd
      have hA := inv_accrue h now
      have hpos : get? f.positions i = some p := hg
      have hmem : p ∈ f.positions := get?_mem hpos
      have eS := earned_mul_S_le (acc := (accrue f now).acc) p
      have hpamt : p.amount ≤ sumAmt f.positions := g_le_lsum Pos.amount f.positions p hmem
      have hrew : sumRew (setAt f.positions i { settle (accrue f now).acc p with amount := p.amount - amt })
          = sumRew f.positions - p.rewards + (p.rewards + earned (accrue f now).acc p) :=
        lsum_setAt Pos.rewards f.positions i _ p hpos
      have hamt : sumAmt (setAt f.positions i { settle (accrue f now).acc p with amount := p.amount - amt })
          = sumAmt f.positions - p.amount + (p.amount - amt) :=
        lsum_setAt Pos.amount f.positions i _ p hpos
      have hw : sumW (accrue f now).acc (setAt f.positions i { settle (accrue f now).acc p with amount := p.amount - amt })
          = sumW (accrue f now).acc f.positions - p.amount * ((accrue f now).acc - p.mark)
            + (p.amount - amt) * ((accrue f now).acc - (accrue f now).acc) :=
        lsum_setAt (fun q : Pos => q.amount * ((accrue f now).acc - q.mark)) f.positions i _ p hpos
      refine ⟨?_, ?_, hA.hS0, hA.hS1, hA.hSpan, hA.hRate, ?_, ?_, hA.hReward, hA.hAcc⟩
      · show f.total - amt = sumAmt (setAt f.positions i _)
        rw [hamt]; have := h.hTotal; omega
      · exact congrArg (· - amt) hA.hStake
      · intro q hq
        rcases mem_setAt _ i _ q hq with rfl | hq'
        · exact Nat.le_refl _
        · exact hA.hMarks q hq'
      · have hsumRew : sumRew (setAt f.positions i { settle (accrue f now).acc p with amount := p.amount - amt })
            = sumRew f.positions + earned (accrue f now).acc p := by
          rw [hrew, ← Nat.add_assoc]
          exact congrArg (· + earned (accrue f now).acc p)
            (Nat.sub_add_cancel (g_le_lsum Pos.rewards f.positions p hmem))
        have hsumW : sumW (accrue f now).acc (setAt f.positions i { settle (accrue f now).acc p with amount := p.amount - amt })
            = sumW (accrue f now).acc f.positions - p.amount * ((accrue f now).acc - p.mark) := by
          rw [hw, Nat.sub_self, Nat.mul_zero, Nat.add_zero]
        show S * ((accrue f now).paid + sumRew (setAt f.positions i _))
            + sumW (accrue f now).acc (setAt f.positions i _) ≤ S * released (accrue f now)
        rw [hsumRew, hsumW]
        have hmul : S * ((accrue f now).paid + (sumRew f.positions + earned (accrue f now).acc p))
            = S * ((accrue f now).paid + sumRew f.positions) + S * earned (accrue f now).acc p := by
          rw [← Nat.add_assoc, Nat.mul_add]
        have hle : p.amount * ((accrue f now).acc - p.mark) ≤ sumW (accrue f now).acc f.positions :=
          g_le_lsum (fun q : Pos => q.amount * ((accrue f now).acc - q.mark)) f.positions p hmem
        have hled : S * ((accrue f now).paid + sumRew f.positions)
            + sumW (accrue f now).acc f.positions ≤ S * released (accrue f now) := hA.hLedger
        omega
    · rw [ite_eq_right hc] at hwd; simp at hwd

/-! ## Claim -/

theorem released_le_budget' {f : Farm} (h : Inv f) : released f ≤ budget f := released_le_budget h.hS1

theorem sumOwed_le_rewardVault {f : Farm} (h : Inv f) : sumOwed f ≤ f.rewardVault := by
  have h1 := paid_add_owed_le_released h
  have h2 := released_le_budget' h
  have h3 := h.hReward
  omega

theorem owed_le_rewardVault {f : Farm} (h : Inv f) {p : Pos} (hp : p ∈ f.positions) :
    owed f p ≤ f.rewardVault :=
  Nat.le_trans (g_le_lsum (owed f) f.positions p hp) (sumOwed_le_rewardVault h)

theorem inv_claim {f g : Farm} (h : Inv f) {now i due : Nat}
    (hcl : claim f now i = some (g, due)) : Inv g := by
  simp only [claim] at hcl
  cases hg : get? (accrue f now).positions i with
  | none => rw [hg] at hcl; simp at hcl
  | some p =>
    rw [hg] at hcl
    simp only [Option.some.injEq, Prod.mk.injEq] at hcl
    obtain ⟨rfl, rfl⟩ := hcl
    have hA := inv_accrue h now
    have hpos : get? f.positions i = some p := hg
    have hmem : p ∈ f.positions := get?_mem hpos
    have hredeem : owed (accrue f now) p ≤ (accrue f now).rewardVault := owed_le_rewardVault hA hmem
    have hpamt : p.amount ≤ sumAmt f.positions := g_le_lsum Pos.amount f.positions p hmem
    have eS := earned_mul_S_le (acc := (accrue f now).acc) p
    have hrew : sumRew (setAt f.positions i ⟨p.amount, (accrue f now).acc, 0⟩)
        = sumRew f.positions - p.rewards + 0 :=
      lsum_setAt Pos.rewards f.positions i _ p hpos
    have hamt : sumAmt (setAt f.positions i ⟨p.amount, (accrue f now).acc, 0⟩)
        = sumAmt f.positions - p.amount + p.amount :=
      lsum_setAt Pos.amount f.positions i _ p hpos
    have hw : sumW (accrue f now).acc (setAt f.positions i ⟨p.amount, (accrue f now).acc, 0⟩)
        = sumW (accrue f now).acc f.positions - p.amount * ((accrue f now).acc - p.mark)
          + p.amount * ((accrue f now).acc - (accrue f now).acc) :=
      lsum_setAt (fun q : Pos => q.amount * ((accrue f now).acc - q.mark)) f.positions i _ p hpos
    refine ⟨?_, ?_, hA.hS0, hA.hS1, hA.hSpan, hA.hRate, ?_, ?_, ?_, hA.hAcc⟩
    · show f.total = sumAmt (setAt f.positions i _)
      rw [hamt]; have := h.hTotal; omega
    · exact hA.hStake
    · intro q hq
      rcases mem_setAt _ i _ q hq with rfl | hq'
      · exact Nat.le_refl _
      · exact hA.hMarks q hq'
    · have hsumRew : sumRew (setAt f.positions i ⟨p.amount, (accrue f now).acc, 0⟩)
          = sumRew f.positions - p.rewards := by rw [hrew]; omega
      have hsumW : sumW (accrue f now).acc (setAt f.positions i ⟨p.amount, (accrue f now).acc, 0⟩)
          = sumW (accrue f now).acc f.positions - p.amount * ((accrue f now).acc - p.mark) := by
        rw [hw, Nat.sub_self, Nat.mul_zero, Nat.add_zero]
      show S * ((accrue f now).paid + owed (accrue f now) p + sumRew (setAt f.positions i _))
          + sumW (accrue f now).acc (setAt f.positions i _) ≤ S * released (accrue f now)
      rw [hsumRew, hsumW]
      have hdue : owed (accrue f now) p = p.rewards + earned (accrue f now).acc p := rfl
      have hprew : p.rewards ≤ sumRew f.positions := g_le_lsum Pos.rewards f.positions p hmem
      have hmul : S * ((accrue f now).paid + (p.rewards + earned (accrue f now).acc p)
            + (sumRew f.positions - p.rewards))
          = S * ((accrue f now).paid + sumRew f.positions) + S * earned (accrue f now).acc p := by
        have h1 : (accrue f now).paid + (p.rewards + earned (accrue f now).acc p)
            + (sumRew f.positions - p.rewards)
            = ((accrue f now).paid + sumRew f.positions) + earned (accrue f now).acc p := by omega
        rw [h1, Nat.mul_add]
      rw [hdue, hmul]
      have hle : p.amount * ((accrue f now).acc - p.mark) ≤ sumW (accrue f now).acc f.positions :=
        g_le_lsum (fun q : Pos => q.amount * ((accrue f now).acc - q.mark)) f.positions p hmem
      have hled : S * ((accrue f now).paid + sumRew f.positions)
          + sumW (accrue f now).acc f.positions ≤ S * released (accrue f now) := hA.hLedger
      omega
    · show (accrue f now).rewardVault - owed (accrue f now) p
          + ((accrue f now).paid + owed (accrue f now) p) = budget (accrue f now)
      have hb := hA.hReward
      omega

/-! ## EmergencyExit -/

theorem inv_emergencyExit {f g : Farm} (h : Inv f) {i out : Nat}
    (hex : emergencyExit f i = some (g, out)) : Inv g := by
  simp only [emergencyExit] at hex
  cases hg : get? f.positions i with
  | none => rw [hg] at hex; simp at hex
  | some p =>
    rw [hg] at hex
    dsimp only at hex
    by_cases hc : p.amount ≤ f.total
    · rw [ite_eq_left hc] at hex
      simp only [Option.some.injEq, Prod.mk.injEq] at hex
      obtain ⟨rfl, rfl⟩ := hex
      have hpos : get? f.positions i = some p := hg
      have hamt : sumAmt (setAt f.positions i { p with amount := 0 })
          = sumAmt f.positions - p.amount + 0 :=
        lsum_setAt Pos.amount f.positions i _ p hpos
      have hw : sumW f.acc (setAt f.positions i { p with amount := 0 })
          = sumW f.acc f.positions - p.amount * (f.acc - p.mark) + 0 * (f.acc - p.mark) :=
        lsum_setAt (fun q : Pos => q.amount * (f.acc - q.mark)) f.positions i _ p hpos
      have hrw : sumRew (setAt f.positions i { p with amount := 0 }) = sumRew f.positions := by
        have h := lsum_setAt Pos.rewards f.positions i { p with amount := 0 } p hpos
        simp only [sumRew]
        rw [h, Nat.sub_add_cancel (g_le_lsum Pos.rewards f.positions p (get?_mem hpos))]
      refine ⟨?_, ?_, h.hS0, h.hS1, h.hSpan, h.hRate, ?_, ?_, h.hReward, h.hAcc⟩
      · show f.total - p.amount = sumAmt (setAt f.positions i _)
        rw [hamt]; have := h.hTotal; omega
      · exact congrArg (· - p.amount) h.hStake
      · intro q hq
        rcases mem_setAt _ i _ q hq with rfl | hq'
        · exact h.hMarks p (get?_mem hpos)
        · exact h.hMarks q hq'
      · show S * (f.paid + sumRew (setAt f.positions i _))
            + sumW f.acc (setAt f.positions i _) ≤ S * released f
        rw [hrw, hw, Nat.zero_mul, Nat.add_zero]
        have hle : p.amount * (f.acc - p.mark) ≤ sumW f.acc f.positions :=
          g_le_lsum (fun q : Pos => q.amount * (f.acc - q.mark)) f.positions p (get?_mem hpos)
        have hled := h.hLedger
        omega
    · rw [ite_eq_right hc] at hex; simp at hex

/-! ## Abrir una posición -/

theorem inv_openPosition {f : Farm} (h : Inv f) : Inv (openPosition f) := by
  unfold openPosition
  refine ⟨?_, h.hStake, h.hS0, h.hS1, h.hSpan, h.hRate, ?_, ?_, h.hReward, h.hAcc⟩
  · show f.total = sumAmt (f.positions ++ [⟨0, f.acc, 0⟩])
    rw [sumAmt_append, show (⟨0, f.acc, 0⟩ : Pos).amount = 0 from rfl, Nat.add_zero]
    exact h.hTotal
  · intro q hq
    rw [List.mem_append] at hq
    rcases hq with hq | hq
    · exact h.hMarks q hq
    · simp at hq; subst hq; exact Nat.le_refl _
  · show S * (f.paid + sumRew (f.positions ++ [⟨0, f.acc, 0⟩]))
        + sumW f.acc (f.positions ++ [⟨0, f.acc, 0⟩]) ≤ S * released f
    rw [sumRew_append, sumW_append]
    simp only [Nat.sub_self, Nat.mul_zero, Nat.add_zero]
    exact h.hLedger

/-! ## Alcanzabilidad -/

theorem reach_inv {f : Farm} (h : Reach f) : Inv f := by
  induction h with
  | init rate start stop now hinit =>
      unfold openFarm at hinit
      by_cases hc : now ≤ start ∧ start < stop ∧ 0 < rate * (stop - start)
      · rw [ite_eq_left hc] at hinit
        simp only [Option.some.injEq] at hinit
        subst hinit
        have hrate : 0 < rate := by
          cases Nat.eq_zero_or_pos rate with
          | inl h => rw [h] at hc; simp at hc
          | inr h => exact h
        refine ⟨rfl, rfl, Nat.le_refl _, Nat.le_of_lt hc.2.1, hc.2.1, hrate, ?_, ?_, ?_, ?_⟩
        · intro p hp; simp at hp
        · simp [released, sumRew, sumW, lsum]
        · simp [budget]
        · simp
      · rw [ite_eq_right hc] at hinit; simp at hinit
  | step _ hst ih =>
      cases hst with
      | openPosition => exact inv_openPosition ih
      | deposit now i amt hd => exact inv_deposit ih hd
      | withdraw now i amt hw => exact inv_withdraw ih hw
      | harvest now => exact inv_accrue ih now
      | claim now i due hc => exact inv_claim ih hc
      | emergencyExit i out he => exact inv_emergencyExit ih he

/-! ## Deuda acotada y solvencia -/

/-- Nunca se debe ni se ha pagado más de lo que el calendario ha liberado. -/
theorem reach_paid_add_owed_le_released {f : Farm} (h : Reach f) :
    f.paid + sumOwed f ≤ released f := paid_add_owed_le_released (reach_inv h)

/-- Lo pagado más lo debido nunca supera el presupuesto `rate · (stop − start)`. -/
theorem reach_rewards_bounded {f : Farm} (h : Reach f) :
    f.paid + sumOwed f ≤ budget f :=
  Nat.le_trans (reach_paid_add_owed_le_released h) (released_le_budget' (reach_inv h))

/-- El reward vault cubre todo lo que se debe. -/
theorem reach_solvent_rewards {f : Farm} (h : Reach f) : sumOwed f ≤ f.rewardVault :=
  sumOwed_le_rewardVault (reach_inv h)

/-- El stake vault cubre todo el stake (de hecho es igual a él). -/
theorem reach_solvent_stake {f : Farm} (h : Reach f) : sumAmt f.positions ≤ f.stakeVault := by
  have hi := reach_inv h
  rw [hi.hStake, hi.hTotal]
  exact Nat.le_refl _

/-! ## Propiedades de las instrucciones -/

theorem accrue_of_le {f : Farm} {now : Nat} (h : min now f.stop ≤ f.last) : accrue f now = f := by
  unfold accrue
  dsimp only
  rw [ite_eq_left h, ite_eq_left h]

theorem accrue_last_ge (f : Farm) (now : Nat) : min now f.stop ≤ (accrue f now).last := by
  unfold accrue
  dsimp only
  by_cases hle : min now f.stop ≤ f.last
  · rw [ite_eq_left hle]; exact hle
  · rw [ite_eq_right hle]; exact Nat.le_refl _

theorem accrue_acc_ge (f : Farm) (now : Nat) : f.acc ≤ (accrue f now).acc := by
  unfold accrue
  dsimp only
  by_cases hle : min now f.stop ≤ f.last
  · rw [ite_eq_left hle]; exact Nat.le_refl _
  · rw [ite_eq_right hle]
    by_cases hz : f.total = 0
    · rw [ite_eq_left hz]; exact Nat.le_refl _
    · rw [ite_eq_right hz]; exact Nat.le_add_right _ _

/-- Un segundo `accrue` en el mismo slot no hace nada. -/
theorem accrue_idem (f : Farm) (now : Nat) : accrue (accrue f now) now = accrue f now := by
  apply accrue_of_le
  exact accrue_last_ge f now

/-- `Harvest` no mueve stake, ni pagos, ni vaults: sólo el calendario (`last`, `acc`). -/
theorem harvest_fields (f : Farm) (now : Nat) :
    (harvest f now).positions = f.positions ∧ (harvest f now).total = f.total ∧
    (harvest f now).paid = f.paid ∧ (harvest f now).rewardVault = f.rewardVault ∧
    (harvest f now).stakeVault = f.stakeVault := ⟨rfl, rfl, rfl, rfl, rfl⟩

/-- Con el mismo `mark`, más `acc` nunca da menos. -/
theorem earned_mono_acc {p : Pos} {acc acc' : Nat} (h : p.mark ≤ acc) (h' : acc ≤ acc') :
    earned acc p ≤ earned acc' p := by
  simp only [earned]
  exact Nat.div_le_div_right (Nat.mul_le_mul_left _ (by omega))

/-- En un estado alcanzable, `Withdraw amt` con `amt ≤ stake` de la posición `p` siempre tiene éxito. -/
theorem withdraw_succeeds {f : Farm} (h : Inv f) {now i amt : Nat} {p : Pos}
    (hp : get? f.positions i = some p) (ha : amt ≤ p.amount) :
    (withdraw f now i amt).isSome := by
  simp only [withdraw]
  have hpos : get? (accrue f now).positions i = some p := hp
  rw [hpos]
  dsimp only
  have htot : amt ≤ (accrue f now).total := by
    show amt ≤ f.total
    rw [h.hTotal]
    exact Nat.le_trans ha (g_le_lsum Pos.amount f.positions p (get?_mem hp))
  rw [ite_eq_left ⟨ha, htot⟩]
  rfl

/-- `Withdraw` baja el stake y el total exactamente `amt`, y liquida las recompensas de la posición
(`mark := acc` y lo ganado queda en `rewards`): retirar no quema lo ganado. -/
theorem withdraw_settles {f f' : Farm} {now i amt : Nat} {p : Pos}
    (hp : get? f.positions i = some p)
    (hwd : withdraw f now i amt = some f') :
    f'.total = f.total - amt ∧ f'.stakeVault = f.stakeVault - amt ∧
    get? f'.positions i = some { amount := p.amount - amt, mark := (accrue f now).acc,
                                  rewards := p.rewards + earned (accrue f now).acc p } := by
  simp only [withdraw] at hwd
  have hpos : get? (accrue f now).positions i = some p := hp
  rw [hpos] at hwd
  dsimp only at hwd
  by_cases hc : amt ≤ p.amount ∧ amt ≤ (accrue f now).total
  · rw [ite_eq_left hc] at hwd
    simp only [Option.some.injEq] at hwd
    subst hwd
    refine ⟨rfl, rfl, ?_⟩
    have hlen : i < (accrue f now).positions.length := get?_isSome_iff.mp (by rw [hpos]; rfl)
    rw [get?_setAt (accrue f now).positions i i _ hlen]
    simp
    exact ⟨rfl, rfl⟩
  · rw [ite_eq_right hc] at hwd; simp at hwd

/-- `EmergencyExit` tiene éxito para todo índice válido, sin depender de la lógica de recompensas. -/
theorem exit_always_succeeds {f : Farm} (h : Inv f) (i : Nat) :
    (emergencyExit f i).isSome ↔ (get? f.positions i).isSome := by
  unfold emergencyExit
  cases hg : get? f.positions i with
  | none => simp
  | some p =>
    have hamt : p.amount ≤ f.total := by
      rw [h.hTotal]
      exact g_le_lsum Pos.amount f.positions p (get?_mem hg)
    dsimp only
    rw [ite_eq_left hamt]
    simp

/-- `EmergencyExit` devuelve exactamente el stake de la posición, la deja a cero y no toca `acc`, `last`,
`paid`, `total` ni `rewards` (más que bajar `total`) — no lee nada de la contabilidad de recompensas. -/
theorem exit_pays_stake {f f' : Farm} {i out : Nat} {p : Pos}
    (hp : get? f.positions i = some p)
    (hex : emergencyExit f i = some (f', out)) :
    out = p.amount ∧ f'.acc = f.acc ∧ f'.last = f.last ∧ f'.paid = f.paid ∧
    f'.total = f.total - p.amount ∧ f'.stakeVault = f.stakeVault - p.amount ∧
    get? f'.positions i = some { p with amount := 0 } := by
  simp only [emergencyExit] at hex
  rw [hp] at hex
  dsimp only at hex
  by_cases hc : p.amount ≤ f.total
  · rw [ite_eq_left hc] at hex
    simp only [Option.some.injEq, Prod.mk.injEq] at hex
    obtain ⟨rfl, rfl⟩ := hex
    refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, ?_⟩
    have hlen : i < f.positions.length := get?_isSome_iff.mp (by rw [hp]; rfl)
    rw [get?_setAt f.positions i i _ hlen]
    simp
  · rw [ite_eq_right hc] at hex; simp at hex

/-- Ninguna instrucción cambia `rate`, `start`, `stop` ni el presupuesto: no hay admin. -/
theorem params_immutable {f f' : Farm} (h : Step f f') :
    f'.rate = f.rate ∧ f'.start = f.start ∧ f'.stop = f.stop := by
  cases h with
  | openPosition => exact ⟨rfl, rfl, rfl⟩
  | deposit now i amt hd =>
      simp only [deposit] at hd
      cases hg : get? (accrue f now).positions i with
      | none => rw [hg] at hd; simp at hd
      | some p =>
          rw [hg] at hd; simp only [Option.some.injEq] at hd; subst hd
          exact ⟨rfl, rfl, rfl⟩
  | withdraw now i amt hw =>
      simp only [withdraw] at hw
      cases hg : get? (accrue f now).positions i with
      | none => rw [hg] at hw; simp at hw
      | some p =>
          rw [hg] at hw; dsimp only at hw
          by_cases hc : amt ≤ p.amount ∧ amt ≤ (accrue f now).total
          · rw [ite_eq_left hc] at hw; simp only [Option.some.injEq] at hw; subst hw
            exact ⟨rfl, rfl, rfl⟩
          · rw [ite_eq_right hc] at hw; simp at hw
  | harvest now => exact ⟨rfl, rfl, rfl⟩
  | claim now i due hc =>
      simp only [claim] at hc
      cases hg : get? (accrue f now).positions i with
      | none => rw [hg] at hc; simp at hc
      | some p =>
          rw [hg] at hc; simp only [Option.some.injEq, Prod.mk.injEq] at hc
          obtain ⟨rfl, _⟩ := hc
          exact ⟨rfl, rfl, rfl⟩
  | emergencyExit i out he =>
      simp only [emergencyExit] at he
      cases hg : get? f.positions i with
      | none => rw [hg] at he; simp at he
      | some p =>
          rw [hg] at he; dsimp only at he
          by_cases hc : p.amount ≤ f.total
          · rw [ite_eq_left hc] at he; simp only [Option.some.injEq, Prod.mk.injEq] at he
            obtain ⟨rfl, _⟩ := he
            exact ⟨rfl, rfl, rfl⟩
          · rw [ite_eq_right hc] at he; simp at he

/-- Reclamar dos veces en el mismo slot no paga dos veces: el primer claim liquida la posición y el
segundo, en el mismo slot, tiene `due = 0`. -/
theorem claim_twice_second_zero {f g : Farm} {now i due : Nat}
    (hc : claim f now i = some (g, due)) :
    ∃ g', claim g now i = some (g', 0) := by
  simp only [claim] at hc
  cases hpos : get? (accrue f now).positions i with
  | none => rw [hpos] at hc; simp at hc
  | some p =>
    rw [hpos] at hc
    simp only [Option.some.injEq, Prod.mk.injEq] at hc
    obtain ⟨rfl, rfl⟩ := hc
    have hlen : i < (accrue f now).positions.length := get?_isSome_iff.mp (by rw [hpos]; rfl)
    have hgpos : get? (setAt (accrue f now).positions i ⟨p.amount, (accrue f now).acc, 0⟩) i
        = some ⟨p.amount, (accrue f now).acc, 0⟩ := by
      rw [get?_setAt (accrue f now).positions i i _ hlen]
      simp
    simp only [claim]
    rw [accrue_of_le (h := accrue_last_ge f now), hgpos]
    dsimp only
    have h0 : owed { accrue f now with paid := (accrue f now).paid + owed (accrue f now) p, rewardVault := (accrue f now).rewardVault - owed (accrue f now) p, positions := setAt (accrue f now).positions i ⟨p.amount, (accrue f now).acc, 0⟩ } ⟨p.amount, (accrue f now).acc, 0⟩ = 0 := by
      simp [owed, earned]
    rw [h0]
    exact ⟨_, rfl⟩

end YieldFarm.Proofs
