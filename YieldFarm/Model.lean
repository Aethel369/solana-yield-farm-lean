/-!
# YieldFarm.Model: el modelo matemático de la granja

Un modelo en `Nat` (sin desbordamientos) de la contabilidad que ejecuta `YieldFarm/Program.lean`:

* `acc` es la recompensa acumulada por unidad en stake, en unidades de `1/S` con `S = 2^64 − 1`. El
  programa la guarda en dos palabras (`acc = accW·S + accF`); `Theorems.acc_two_words` prueba que su
  forma de sumar (parte entera y fracción por separado) es exactamente `⌊r·S/total⌋`.
* Una posición gana `⌊amount·(acc − mark)/S⌋` (`earned`).
* Cada instrucción del programa es una función aquí: `accrue`/`harvest`, `deposit`, `withdraw`, `claim`,
  `emergencyExit`, y `openPosition` (la creación de la cuenta de posición).

Los teoremas están en `YieldFarm/Theorems.lean`. Este archivo sólo define.
-/

namespace YieldFarm.Model

/-- La escala del punto fijo del acumulador: `2^64 − 1`, como `accScale` en el programa. -/
def S : Nat := 18446744073709551615

theorem S_pos : 0 < S := by decide

/-! ## Listas indexadas (posiciones por índice) -/

/-- El elemento `i` de una lista. -/
def get? {α : Type} : List α → Nat → Option α
  | [], _ => none
  | a :: _, 0 => some a
  | _ :: l, i + 1 => get? l i

/-- La lista con el elemento `i` reemplazado (sin efecto si `i` está fuera). -/
def setAt {α : Type} : List α → Nat → α → List α
  | [], _, _ => []
  | _ :: l, 0, x => x :: l
  | a :: l, i + 1, x => a :: setAt l i x

/-- Suma de una magnitud sobre una lista. -/
def lsum {α : Type} (g : α → Nat) : List α → Nat
  | [] => 0
  | a :: l => g a + lsum g l

/-! ## Estado -/

/-- Una posición: stake, `mark` (el `acc` de su última liquidación) y recompensas liquidadas no pagadas. -/
structure Pos where
  amount : Nat
  mark : Nat
  rewards : Nat
deriving Repr, DecidableEq

/-- Una granja: parámetros inmutables (`rate`, `start`, `stop`), calendario (`last`, `acc`), contabilidad
(`total`, `paid`), los saldos de sus dos vaults y sus posiciones. -/
structure Farm where
  rate : Nat
  start : Nat
  stop : Nat
  last : Nat
  acc : Nat
  total : Nat
  paid : Nat
  stakeVault : Nat
  rewardVault : Nat
  positions : List Pos
deriving Repr

/-- El presupuesto depositado al abrir: `rate · (stop − start)`. -/
def budget (f : Farm) : Nat := f.rate * (f.stop - f.start)

/-- Lo liberado por el calendario hasta `last`. -/
def released (f : Farm) : Nat := f.rate * (f.last - f.start)

/-- Lo que una posición ganó desde su `mark`, con el acumulador en `acc` (redondeo hacia abajo). -/
def earned (acc : Nat) (p : Pos) : Nat := p.amount * (acc - p.mark) / S

/-- Lo que se le debe a una posición con el calendario tal como está. -/
def owed (f : Farm) (p : Pos) : Nat := p.rewards + earned f.acc p

def sumAmt (l : List Pos) : Nat := lsum Pos.amount l
def sumRew (l : List Pos) : Nat := lsum Pos.rewards l
/-- Lo ganado y no liquidado por todas las posiciones, sin redondear (por `S`). -/
def sumW (acc : Nat) (l : List Pos) : Nat := lsum (fun p => p.amount * (acc - p.mark)) l
/-- Lo que se debe a todas las posiciones. -/
def sumOwed (f : Farm) : Nat := lsum (owed f) f.positions

/-! ## Instrucciones -/

/-- `InitializeFarm`: comprobaciones del programa (`now ≤ start < stop`, presupuesto no nulo) y el
presupuesto completo depositado en el reward vault. -/
def openFarm (rate start stop now : Nat) : Option Farm :=
  if now ≤ start ∧ start < stop ∧ 0 < rate * (stop - start) then
    some { rate, start, stop, last := start, acc := 0, total := 0, paid := 0,
           stakeVault := 0, rewardVault := rate * (stop - start), positions := [] }
  else none

/-- Lleva el calendario hasta `now` (`accrue` del programa). Escrito con `last` y `acc` calculados aparte para
que el resto de campos de la granja sean los de `f` por definición. -/
def accrue (f : Farm) (now : Nat) : Farm :=
  let t := min now f.stop
  let last' := if t ≤ f.last then f.last else t
  let acc' := if t ≤ f.last then f.acc
              else if f.total = 0 then f.acc
              else f.acc + f.rate * (t - f.last) * S / f.total
  { rate := f.rate, start := f.start, stop := f.stop, last := last', acc := acc',
    total := f.total, paid := f.paid, stakeVault := f.stakeVault, rewardVault := f.rewardVault,
    positions := f.positions }

theorem accrue_fields (f : Farm) (now : Nat) :
    (accrue f now).rate = f.rate ∧ (accrue f now).start = f.start ∧
    (accrue f now).stop = f.stop ∧ (accrue f now).total = f.total ∧
    (accrue f now).paid = f.paid ∧ (accrue f now).stakeVault = f.stakeVault ∧
    (accrue f now).rewardVault = f.rewardVault ∧ (accrue f now).positions = f.positions :=
  ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

/-- `Harvest`: sólo el calendario. -/
def harvest (f : Farm) (now : Nat) : Farm := accrue f now

/-- Liquidar una posición: sus ganancias pasan a `rewards` y `mark` sube a `acc`. -/
def settle (acc : Nat) (p : Pos) : Pos :=
  { amount := p.amount, mark := acc, rewards := p.rewards + earned acc p }

/-- La cuenta de posición recién creada (todo a cero en el programa; aquí con `mark = acc`, que es lo que
la primera liquidación le da). -/
def openPosition (f : Farm) : Farm :=
  { f with positions := f.positions ++ [⟨0, f.acc, 0⟩] }

/-- `Deposit amt` de la posición `i`. -/
def deposit (f : Farm) (now i amt : Nat) : Option Farm :=
  let g := accrue f now
  match get? g.positions i with
  | none => none
  | some p =>
    some { g with total := g.total + amt, stakeVault := g.stakeVault + amt,
                  positions := setAt g.positions i { settle g.acc p with amount := p.amount + amt } }

/-- `Withdraw amt` de la posición `i`: falla si `amt` supera su stake (error 9 del programa). -/
def withdraw (f : Farm) (now i amt : Nat) : Option Farm :=
  let g := accrue f now
  match get? g.positions i with
  | none => none
  | some p =>
    if amt ≤ p.amount ∧ amt ≤ g.total then
      some { g with total := g.total - amt, stakeVault := g.stakeVault - amt,
                    positions := setAt g.positions i { settle g.acc p with amount := p.amount - amt } }
    else none

/-- `ClaimRewards` de la posición `i`: el nuevo estado y lo pagado. -/
def claim (f : Farm) (now i : Nat) : Option (Farm × Nat) :=
  let g := accrue f now
  match get? g.positions i with
  | none => none
  | some p =>
    let due := owed g p
    some ({ g with paid := g.paid + due, rewardVault := g.rewardVault - due,
                   positions := setAt g.positions i ⟨p.amount, g.acc, 0⟩ }, due)

/-- `EmergencyExit` de la posición `i`: devuelve todo el stake sin tocar el estado de recompensas. Sólo
falla (como el `checkedSub64` del programa) si `total < amount`. -/
def emergencyExit (f : Farm) (i : Nat) : Option (Farm × Nat) :=
  match get? f.positions i with
  | none => none
  | some p =>
    if p.amount ≤ f.total then
      some ({ f with total := f.total - p.amount, stakeVault := f.stakeVault - p.amount,
                     positions := setAt f.positions i { p with amount := 0 } }, p.amount)
    else none

/-! ## Ejecuciones -/

/-- Un paso: cualquier instrucción, con cualquier parámetro, en cualquier slot (el reloj puede ir hacia
atrás: `accrue` lo ignora). -/
inductive Step : Farm → Farm → Prop
  | openPosition (f : Farm) : Step f (openPosition f)
  | deposit {f f' : Farm} (now i amt : Nat) : deposit f now i amt = some f' → Step f f'
  | withdraw {f f' : Farm} (now i amt : Nat) : withdraw f now i amt = some f' → Step f f'
  | harvest (f : Farm) (now : Nat) : Step f (harvest f now)
  | claim {f f' : Farm} (now i due : Nat) : claim f now i = some (f', due) → Step f f'
  | emergencyExit {f f' : Farm} (i out : Nat) : emergencyExit f i = some (f', out) → Step f f'

/-- Los estados alcanzables de una granja: abierta por `initialize`, y luego cualquier secuencia de pasos. -/
inductive Reach : Farm → Prop
  | init {f : Farm} (rate start stop now : Nat) : openFarm rate start stop now = some f → Reach f
  | step {f f' : Farm} : Reach f → Step f f' → Reach f'

end YieldFarm.Model
