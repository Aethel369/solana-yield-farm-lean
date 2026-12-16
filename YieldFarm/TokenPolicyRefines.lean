import Kit
import YieldFarm.TokenPolicy

/-!
# Refinamiento de TokenPolicy: lectura de memoria (intento)

`YieldFarm/TokenPolicy.lean` demuestra propiedades del parser puro `mintExtsOK` sobre listas de
bytes. `YieldFarm/Program.lean` recorre el TLV con `loadU16` sobre la memoria de `SvmState`
(`s.readU16`). Este módulo inicia el refinamiento entre ambos:

* `readU16_toNat_tlvType`: `s.readU16 a` produce exactamente el u16 little-endian que forman
  `s.mem a` y `s.mem (a+1)` — es decir, el que espera `TokenPolicy.tlvType`.
* `readU16_eq_tlvType_mem`: versión con `a = d + off`, directamente aplicable a
  `Program.mintExts` en `loadU16 d off`.

Lo que **no** se demuestra aquí (documentado en `AUDIT.md` §12.b y §13):
1. que la lista `bytes` que consume `mintExtsOK` coincide con el corte de memoria
   `[s.mem (d+off), s.mem (d+off+1), …]` de longitud `len - off` (requiere lemas de aritmética
   UInt64 sin desbordamiento y de `List.drop` sobre el corte),
2. que el bucle recursivo de `Program.mintExts` (con `fuel`, terminación y cheques `len < off+4`)
   se corresponde con la recursión de `mintExtsOK`; los casos de truncamiento y de longitud `l`
   que salta más allá de `len` sí tienen lemas puros en `TokenPolicy.lean`
   (`mintExtsOK_short`, `mintExtsOK_overshoot`).
-/

namespace YieldFarm.TokenPolicyRefines

open LeanSVM Kit
open YieldFarm.TokenPolicy

/-- El u16 little-endian que forma `SvmState.readU16` a partir de dos bytes es `tlvType`. -/
theorem readU16_toNat_tlvType (b0 b1 : UInt8) :
    (((b0.toUInt16) ||| (b1.toUInt16 <<< 8))).toNat =
      tlvType b0 b1 := by
  unfold tlvType
  have hs : ((b1.toUInt16 <<< 8)).toNat = 256 * b1.toNat := by
    rw [UInt16.toNat_shiftLeft, UInt8.toNat_toUInt16]
    simp
    rw [Nat.shiftLeft_eq]
    have hlt := b1.toNat_lt
    rw [Nat.mod_eq_of_lt]
    · have hpow : (2 : Nat) ^ 8 = 256 := by decide
      rw [hpow]
      omega
    · have hpow : (2 : Nat) ^ 8 = 256 := by decide
      rw [hpow]
      omega
  rw [UInt16.toNat_or, hs, UInt8.toNat_toUInt16]
  have hb0 : b0.toNat < 2 ^ 8 := b0.toNat_lt
  have h := Nat.two_pow_add_eq_or_of_lt (i := 8) (b := b0.toNat) (a := b1.toNat) hb0
  rw [Nat.or_comm, ← h]
  have hpow : (2 : Nat) ^ 8 = 256 := by decide
  rw [hpow]
  omega

/-- Lectura de un u16 en la memoria de la SVM: coincide con `tlvType` de sus dos bytes. -/
theorem readU16_eq_tlvType_mem (s : SvmState) (a : UInt64) :
    (s.readU16 a).toNat = tlvType (s.mem a) (s.mem (a + 1)) := by
  unfold SvmState.readU16
  exact readU16_toNat_tlvType (s.mem a) (s.mem (a + 1))

/-- Aplicado al puntero de datos y al offset `off`: el `loadU16 d off` del programa lee el
mismo tipo little-endian que `tlvType` sobre los dos bytes de memoria. -/
theorem readU16_eq_tlvType_mem_add (s : SvmState) (d off : UInt64) :
    (s.readU16 (d + off)).toNat =
      tlvType (s.mem (d + off)) (s.mem ((d + off) + 1)) :=
  readU16_eq_tlvType_mem s (d + off)

end YieldFarm.TokenPolicyRefines
