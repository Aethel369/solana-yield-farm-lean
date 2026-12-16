import Kit

/-!
# Política de extensiones Token-2022 (función pura y teoremas)

`Program.mintExts` recorre el TLV de un mint Token-2022 desde el offset 166: cada entrada es
`tipo : u16 LE`, `longitud : u16 LE`, `valor : longitud bytes`. La política de YieldFarm admite
sólo extensiones de tipo 18..23 (metadatos y grupos), que no participan en las transferencias.
Cualquier extensión fuera de ese rango (transfer fee, transfer hook, permanent delegate,
interest bearing, default account state, etc.) se rechaza con `badMint = Custom(7)`.

Este módulo extrae esa decisión a funciones **puras** sobre bytes (`List UInt8`) y demuestra:
* `mintExtsOK_rejects_dangerous`: si el TLV alcanza una entrada con un tipo no admitido,
  `mintExtsOK` devuelve `false`.
* `mintExtsOK_accepts_safe`: si todas las entradas alcanzadas son de tipo 18..23 y terminan
  antes de agotar el combustible, el filtro devuelve `true` (o sea, no rechaza por extensión).
* Ejemplos: tipos 1, 6, 10, 12, 14, 15 devuelven `false`; tipos 18..23 devuelven `true`.

`mintExts` en `Program.lean` usa exactamente la misma condición (`18 ≤ tipo ≤ 23`) y el mismo
recorrido; la correspondencia entre la lectura de memoria de la mónada y este parser puro se
cubre con las pruebas LiteSVM (`token2022_tests`), no con una prueba de refinamiento bytecode.
-/

namespace YieldFarm.TokenPolicy

/-- Tipo u16 little-endian de una entrada TLV. -/
def tlvType (b0 b1 : UInt8) : Nat := b0.toNat + 256 * b1.toNat
/-- Longitud u16 little-endian de una entrada TLV. -/
def tlvLen (b2 b3 : UInt8) : Nat := b2.toNat + 256 * b3.toNat

/-- Predicado puro: ¿es un tipo de extensión admitido (18..23, metadatos/grupos)? -/
def allowedExt (t : Nat) : Bool := decide (18 ≤ t ∧ t ≤ 23)

/-- Parser puro del TLV (sin el prefijo de 166 bytes): mismas reglas que `Program.mintExts`.
* `fuel = 0` → `false` (el programa falla con `badMint` si agota las 8 entradas);
* menos de 4 bytes restantes → `true` (no hay más entradas);
* tipo 0 → `true` (terminador);
* tipo 18..23 → salta `4 + longitud` bytes y sigue;
* cualquier otro tipo → `false`. -/
def mintExtsOK : Nat → List UInt8 → Bool
  | 0, _ => false
  | _ + 1, [] => true
  | _ + 1, [_] => true
  | _ + 1, [_, _] => true
  | _ + 1, [_, _, _] => true
  | fuel + 1, b0 :: b1 :: b2 :: b3 :: rest =>
      let t := tlvType b0 b1
      if t = 0 then true
      else if 18 ≤ t ∧ t ≤ 23 then mintExtsOK fuel (rest.drop (tlvLen b2 b3))
      else false

/-- Un TLV "peligroso": siguiendo el mismo recorrido se alcanza una entrada con tipo ≠ 0
fuera de 18..23. -/
inductive ReachesDangerous : List UInt8 → Prop
  | head {b0 b1 b2 b3 rest} :
      tlvType b0 b1 ≠ 0 →
      ¬ (18 ≤ tlvType b0 b1 ∧ tlvType b0 b1 ≤ 23) →
      ReachesDangerous (b0 :: b1 :: b2 :: b3 :: rest)
  | tail {b0 b1 b2 b3 rest} :
      tlvType b0 b1 ≠ 0 →
      (18 ≤ tlvType b0 b1 ∧ tlvType b0 b1 ≤ 23) →
      ReachesDangerous (rest.drop (tlvLen b2 b3)) →
      ReachesDangerous (b0 :: b1 :: b2 :: b3 :: rest)

/-- Un TLV "seguro": con combustible suficiente (`fuel ≥ 1`), todas las entradas alcanzadas
son admitidas, o termina, o quedan menos de 4 bytes. No hay `SafeTLV 0`: el parser con
combustible 0 rechaza siempre. -/
inductive SafeTLV : Nat → List UInt8 → Prop
  | short1 (fuel : Nat) (b0 : UInt8) : SafeTLV (fuel + 1) [b0]
  | short2 (fuel : Nat) (b0 b1 : UInt8) : SafeTLV (fuel + 1) [b0, b1]
  | short3 (fuel : Nat) (b0 b1 b2 : UInt8) : SafeTLV (fuel + 1) [b0, b1, b2]
  | term (fuel : Nat) {b0 b1 b2 b3 : UInt8} {rest : List UInt8} (h : tlvType b0 b1 = 0) :
      SafeTLV (fuel + 1) (b0 :: b1 :: b2 :: b3 :: rest)
  | allow (fuel : Nat) {b0 b1 b2 b3 : UInt8} {rest : List UInt8}
      (h0 : tlvType b0 b1 ≠ 0) (ha : 18 ≤ tlvType b0 b1 ∧ tlvType b0 b1 ≤ 23)
      (ht : SafeTLV fuel (rest.drop (tlvLen b2 b3))) :
      SafeTLV (fuel + 1) (b0 :: b1 :: b2 :: b3 :: rest)

theorem mintExtsOK_rejects_dangerous :
    ∀ (fuel : Nat) {tlv : List UInt8}, ReachesDangerous tlv → mintExtsOK fuel tlv = false
  | 0, _, _ => rfl
  | fuel + 1, _, h => by
      cases h with
      | @head b0 b1 b2 b3 rest h0 hbad =>
          simp only [mintExtsOK]
          rw [ite_eq_right h0, ite_eq_right hbad]
      | @tail b0 b1 b2 b3 rest h0 hallow hd =>
          simp only [mintExtsOK]
          rw [ite_eq_right h0, ite_eq_left hallow]
          exact mintExtsOK_rejects_dangerous fuel hd

theorem mintExtsOK_accepts_safe :
    ∀ {fuel : Nat} {tlv : List UInt8}, SafeTLV fuel tlv → mintExtsOK fuel tlv = true
  | 0, _, h => by cases h
  | fuel + 1, _, h => by
      cases h with
      | @short1 _ b0 => rfl
      | @short2 _ b0 b1 => rfl
      | @short3 _ b0 b1 b2 => rfl
      | @term _ b0 b1 b2 b3 rest hEq =>
          simp only [mintExtsOK]
          rw [ite_eq_left hEq]
      | @allow f b0 b1 b2 b3 rest h0 hallow ht =>
          simp only [mintExtsOK]
          rw [ite_eq_right h0, ite_eq_left hallow]
          exact mintExtsOK_accepts_safe ht

/-- Menos de 4 bytes restantes (`len < off + 4` en el programa) y combustible positivo: el
parser acepta. Cubre los casos de truncamiento del TLV. -/
theorem mintExtsOK_short {fuel : Nat} {tlv : List UInt8}
    (hlen : tlv.length < 4) (hfuel : 0 < fuel) : mintExtsOK fuel tlv = true := by
  cases fuel with
  | zero => simp at hfuel
  | succ f =>
    match tlv with
    | [] => rfl
    | [_] => rfl
    | [_, _] => rfl
    | [_, _, _] => rfl
    | a :: b :: c :: d :: rest =>
        exfalso
        have hge : 4 ≤ (a :: b :: c :: d :: rest).length := by simp
        omega

/-- Si una entrada permitida declara una longitud `l` que salta más allá de los bytes
restantes (`rest.length ≤ l`), el siguiente paso del parser puro ve la lista vacía.
Con `fuel ≥ 1` (es decir, combustible `fuel + 1 ≥ 2` para esta entrada) el parser acepta,
igual que `Program.mintExts` cuando `off + 4 + l` supera `len` sin desbordar 64 bits. -/
theorem mintExtsOK_overshoot {fuel : Nat} {b0 b1 b2 b3 : UInt8} {rest : List UInt8}
    (h0 : tlvType b0 b1 ≠ 0)
    (ha : 18 ≤ tlvType b0 b1 ∧ tlvType b0 b1 ≤ 23)
    (hov : rest.length ≤ tlvLen b2 b3)
    (hfuel : 1 ≤ fuel) :
    mintExtsOK (fuel + 1) (b0 :: b1 :: b2 :: b3 :: rest) = true := by
  simp only [mintExtsOK]
  rw [ite_eq_right h0, ite_eq_left ha]
  have hdrop : rest.drop (tlvLen b2 b3) = [] := List.drop_eq_nil_of_le hov
  rw [hdrop]
  cases fuel with
  | zero => omega
  | succ f => rfl

/-- Una entrada TLV permitida de longitud 0: tipo 18 (MetadataPointer), `l = 0`. -/
def allowedEntry : List UInt8 := [18, 0, 0, 0]

/-- `k` entradas permitidas consecutivas (cada una de 4 bytes, `l = 0`). -/
def allowedEntries : Nat → List UInt8
  | 0 => []
  | k + 1 => allowedEntry ++ allowedEntries k

/-- Con combustible `k + 1` se aceptan `k` entradas permitidas seguidas de un terminador
`tipo = 0`; con combustible `k` NO se aceptan: el chequeo `fuel = 0` va antes que el de
`len < off + 4`/terminador, así que tras agotar el combustible se falla con `badMint`. -/
theorem mintExtsOK_fuel_bound (k : Nat) :
    mintExtsOK (k + 1) (allowedEntries k ++ [0, 0, 0, 0]) = true ∧
    mintExtsOK k (allowedEntries k ++ [0, 0, 0, 0]) = false := by
  induction k with
  | zero =>
      constructor <;> decide
  | succ k ih =>
      constructor
      · simp [allowedEntries, allowedEntry, mintExtsOK, tlvType, tlvLen, ih.1]
      · simp [allowedEntries, allowedEntry, mintExtsOK, tlvType, tlvLen, ih.2]

/-- Alias con el nombre pedido en `AUDIT.md` §12.b. -/
theorem mintExts_fuel_bound (k : Nat) :
    mintExtsOK (k + 1) (allowedEntries k ++ [0, 0, 0, 0]) = true ∧
    mintExtsOK k (allowedEntries k ++ [0, 0, 0, 0]) = false :=
  mintExtsOK_fuel_bound k

/-- Ejemplos concretos de la política. -/
example : mintExtsOK 8 [1, 0, 0, 0] = false := by decide
example : mintExtsOK 8 [6, 0, 0, 0] = false := by decide
example : mintExtsOK 8 [10, 0, 0, 0] = false := by decide
example : mintExtsOK 8 [12, 0, 0, 0] = false := by decide
example : mintExtsOK 8 [14, 0, 0, 0] = false := by decide
example : mintExtsOK 8 [15, 0, 0, 0] = false := by decide
example : mintExtsOK 8 [18, 0, 0, 0] = true := by decide
example : mintExtsOK 8 [23, 0, 0, 0] = true := by decide
example : mintExtsOK 8 [18, 0, 4, 0, 0, 0, 0, 0, 14, 0, 0, 0] = false := by decide
example : mintExtsOK 8 [18, 0, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0] = true := by decide
-- Un tipo peligroso en la primera entrada lo rechaza, sea cual sea el resto:
example (rest : List UInt8) (b2 b3 : UInt8) :
    mintExtsOK 8 (14 :: 0 :: b2 :: b3 :: rest) = false := by
  have h : ReachesDangerous (14 :: (0 : UInt8) :: b2 :: b3 :: rest) :=
    ReachesDangerous.head (by decide) (by decide)
  exact mintExtsOK_rejects_dangerous 8 h

end YieldFarm.TokenPolicy
