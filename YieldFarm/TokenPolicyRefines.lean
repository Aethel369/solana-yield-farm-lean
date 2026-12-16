import LeanSVM
import YieldFarm.Program
import YieldFarm.TokenPolicy

/-!
# Refinamiento de TokenPolicy: de la memoria de `SvmState` a `mintExtsOK`

`YieldFarm/TokenPolicy.lean` demuestra propiedades del parser puro `mintExtsOK` sobre listas de
bytes. `YieldFarm/Program.lean` recorre el TLV con `loadU16` sobre la memoria de `SvmState`.
Este módulo cierra la correspondencia:

* `readU16_toNat_tlvType` / `readU16_eq_tlvType_mem`: `SvmState.readU16` es exactamente el u16
  little-endian `tlvType` de dos bytes de memoria.
* `bytesAt s d off len`: el corte de memoria `[s.mem (d+off), …]` de longitud `len - off`.
* `mintExtsOK_fuel_bound` (en `TokenPolicy.lean`): con combustible `k+1` se aceptan `k` entradas
  permitidas + terminador, con combustible `k` no; formaliza el orden `fuel = 0` antes que
  `len < off + 4`.
* `mintExts_reads_exactly_tlv`: bajo las cotas `len + 70000 < 2^64` y `off + 4 < 2^64` (sin
  desbordamiento UInt64), `Program.mintExts d len off fuel s` devuelve `.ok () s` sii
  `mintExtsOK fuel.toNat (bytesAt s d off.toNat len.toNat)`, y `.err E.badMint s` si no; el estado
  no cambia. El caso concreto de `checkToken` es `mintExts_166_reads_exactly_tlv`.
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


theorem toNat_add_of_lt (a b : UInt64) (h : a.toNat + b.toNat < 2 ^ 64) :
    (a + b).toNat = a.toNat + b.toNat := by
  rw [UInt64.toNat_add, Nat.mod_eq_of_lt h]

theorem toNat_sub_one (x : UInt64) (hx : x ≠ 0) :
    (x - 1).toNat = x.toNat - 1 := by
  rw [UInt64.toNat_sub]
  have h1lit : (1 : UInt64).toNat = 1 := rfl
  rw [h1lit]
  have h1 : 1 ≤ x.toNat := by
    have hne : x.toNat ≠ 0 := fun h => hx (UInt64.toNat_inj.mp (by simpa using h))
    omega
  have h2 : x.toNat < 2 ^ 64 := x.toNat_lt
  have hrew : 2 ^ 64 - 1 + x.toNat = (x.toNat - 1) + 1 * 2 ^ 64 := by omega
  rw [hrew, Nat.add_mul_mod_self_right, Nat.mod_eq_of_lt]
  omega



theorem one_toNat : (1 : UInt64).toNat = 1 := rfl
theorem two_toNat : (2 : UInt64).toNat = 2 := rfl
theorem three_toNat : (3 : UInt64).toNat = 3 := rfl
theorem four_toNat : (4 : UInt64).toNat = 4 := rfl

theorem ofNat_add_const (x k : UInt64) (h : x.toNat + k.toNat < 2 ^ 64) :
    UInt64.ofNat (x.toNat + k.toNat) = x + k := by
  have ht : (x + k).toNat = x.toNat + k.toNat := toNat_add_of_lt x k h
  rw [← ht, UInt64.ofNat_toNat]

theorem mem_prefix1 (s : SvmState) (d off : UInt64) :
    s.mem (d + off) = s.mem (d + UInt64.ofNat off.toNat) := by
  rw [UInt64.ofNat_toNat]

theorem mem_prefix_add (s : SvmState) (d off k : UInt64)
    (h : off.toNat + k.toNat < 2 ^ 64) :
    s.mem ((d + off) + k) = s.mem (d + UInt64.ofNat (off.toNat + k.toNat)) := by
  rw [ofNat_add_const off k h, UInt64.add_assoc]

theorem mem_prefix_add1 (s : SvmState) (d off : UInt64)
    (h : off.toNat + 1 < 2 ^ 64) :
    s.mem ((d + off) + 1) = s.mem (d + UInt64.ofNat (off.toNat + 1)) := by
  have := mem_prefix_add s d off 1 (by simpa [one_toNat] using h)
  simpa [one_toNat] using this

theorem mem_prefix_add2 (s : SvmState) (d off : UInt64)
    (h : off.toNat + 2 < 2 ^ 64) :
    s.mem ((d + off) + 2) = s.mem (d + UInt64.ofNat (off.toNat + 2)) := by
  have := mem_prefix_add s d off 2 (by simpa [two_toNat] using h)
  simpa [two_toNat] using this

theorem mem_prefix_add3 (s : SvmState) (d off : UInt64)
    (h : off.toNat + 3 < 2 ^ 64) :
    s.mem ((d + off) + 3) = s.mem (d + UInt64.ofNat (off.toNat + 3)) := by
  have := mem_prefix_add s d off 3 (by simpa [three_toNat] using h)
  simpa [three_toNat] using this

def bytesAt (s : SvmState) (d : UInt64) (off len : Nat) : List UInt8 :=
  (List.range' off (len - off) 1).map (fun i => s.mem (d + UInt64.ofNat i))

theorem map_drop (f : α → β) (l : List α) (k : Nat) :
    (l.map f).drop k = (l.drop k).map f := by
  induction l generalizing k with
  | nil => cases k <;> rfl
  | cons a l ih =>
      cases k with
      | zero => rfl
      | succ k => simp only [List.map_cons, List.drop_succ_cons]; exact ih k


theorem bytesAt_length (s : SvmState) (d : UInt64) (off len : Nat) :
    (bytesAt s d off len).length = len - off := by
  simp [bytesAt]

theorem bytesAt_drop (s : SvmState) (d : UInt64) (off len k : Nat) :
    (bytesAt s d off len).drop k = bytesAt s d (off + k) len := by
  unfold bytesAt
  rw [map_drop, List.drop_range']
  simp only [Nat.mul_one]
  congr 2
  omega

theorem bytesAt_cons (s : SvmState) (d : UInt64) (off len : Nat) (h : off < len) :
    bytesAt s d off len =
      s.mem (d + UInt64.ofNat off) :: bytesAt s d (off + 1) len := by
  unfold bytesAt
  have hsub : len - off = (len - (off + 1)) + 1 := by omega
  rw [hsub, List.range'_succ]
  simp only [List.map_cons]



theorem bytesAt_head2_nat (s : SvmState) (d : UInt64) (off len : Nat)
    (h2 : off + 2 ≤ len) :
    bytesAt s d off len =
      s.mem (d + UInt64.ofNat off) ::
        s.mem (d + UInt64.ofNat (off + 1)) :: bytesAt s d (off + 2) len := by
  have hlt : off < len := by omega
  rw [bytesAt_cons s d off len hlt]
  have hlt1 : off + 1 < len := by omega
  rw [bytesAt_cons s d (off + 1) len hlt1]

theorem bytesAt_head4_nat (s : SvmState) (d : UInt64) (off len : Nat)
    (h4 : off + 4 ≤ len) :
    bytesAt s d off len =
      s.mem (d + UInt64.ofNat off) ::
        s.mem (d + UInt64.ofNat (off + 1)) ::
          s.mem (d + UInt64.ofNat (off + 2)) ::
            s.mem (d + UInt64.ofNat (off + 3)) ::
              bytesAt s d (off + 4) len := by
  rw [bytesAt_head2_nat s d off len (by omega)]
  rw [bytesAt_head2_nat s d (off + 2) len (by omega)]



theorem bytesAt_head4_u (s : SvmState) (d off : UInt64) (len : Nat)
    (h4 : off.toNat + 4 ≤ len) (h3 : off.toNat + 3 < 2 ^ 64) :
    bytesAt s d off.toNat len =
      s.mem (d + off) :: s.mem ((d + off) + 1) ::
        s.mem ((d + off) + 2) :: s.mem ((d + off) + 3) ::
          bytesAt s d (off.toNat + 4) len := by
  rw [bytesAt_head4_nat s d off.toNat len h4]
  rw [← mem_prefix1 s d off]
  rw [← mem_prefix_add1 s d off (by omega)]
  rw [← mem_prefix_add2 s d off (by omega)]
  rw [← mem_prefix_add3 s d off h3]

theorem toNat_off_add4 (off : UInt64) (h : off.toNat + 4 < 2 ^ 64) :
    (off + 4).toNat = off.toNat + 4 := by
  rw [toNat_add_of_lt off 4 (by rw [four_toNat]; exact h), four_toNat]

theorem toNat_off_add4_l (off : UInt64) (l : UInt16)
    (h : off.toNat + 4 + l.toNat < 2 ^ 64) :
    (off + 4 + l.toUInt64).toNat = off.toNat + 4 + l.toNat := by
  have h1 : off.toNat + 4 < 2 ^ 64 := by omega
  rw [toNat_add_of_lt (off + 4) l.toUInt64 (by
        rw [toNat_off_add4 off h1]; exact h)]
  rw [toNat_off_add4 off h1]
  congr 1

theorem mintExts_reads_aux (n : Nat) :
    ∀ (d len off fuel : UInt64) (s : SvmState),
      fuel.toNat = n →
      len.toNat + 70000 < 2 ^ 64 →
      off.toNat + 4 < 2 ^ 64 →
      YieldFarm.mintExts d len off fuel s =
        (if YieldFarm.TokenPolicy.mintExtsOK fuel.toNat (bytesAt s d off.toNat len.toNat)
          then .ok () s else .err YieldFarm.E.badMint s) := by
  induction n with
  | zero =>
      intro d len off fuel s hf hLen hOff
      have hf0 : fuel = 0 := by
        apply UInt64.toNat_inj.mp
        rw [hf]
        rfl
      rw [YieldFarm.mintExts.eq_def]
      simp [hf0, YieldFarm.TokenPolicy.mintExtsOK, LeanSVM.SolanaM.fail]
  | succ n ih =>
      intro d len off fuel s hf hLen hOff
      have hf0 : fuel ≠ 0 := by
        intro h; subst h; simp at hf
      rw [YieldFarm.mintExts.eq_def]
      rw [dite_eq_right hf0]
      by_cases hsmall : len < off + 4
      · have hlt : len.toNat < off.toNat + 4 := by
          have h := (UInt64.lt_iff_toNat_lt.mp hsmall)
          rwa [toNat_off_add4 off hOff] at h
        have hblen : (bytesAt s d off.toNat len.toNat).length < 4 := by
          rw [bytesAt_length]
          omega
        have hfuelpos : 0 < fuel.toNat := by omega
        have hok : YieldFarm.TokenPolicy.mintExtsOK fuel.toNat
            (bytesAt s d off.toNat len.toNat) = true :=
          YieldFarm.TokenPolicy.mintExtsOK_short hblen hfuelpos
        rw [ite_eq_left hok]
        simp only [hsmall, ↓reduceIte]
        rfl
      · have hge : off.toNat + 4 ≤ len.toNat := by
          have hnotlt : ¬ len.toNat < off.toNat + 4 := by
            intro h
            apply hsmall
            apply UInt64.lt_iff_toNat_lt.mpr
            rw [toNat_off_add4 off hOff]
            exact h
          omega
        have hslice := bytesAt_head4_u s d off len.toNat hge (by omega)
        have ht_eq : (s.readU16 (d + off)).toNat =
            YieldFarm.TokenPolicy.tlvType (s.mem (d + off)) (s.mem ((d + off) + 1)) :=
          YieldFarm.TokenPolicyRefines.readU16_eq_tlvType_mem s (d + off)
        have hl_eq : (s.readU16 (d + (off + 2))).toNat =
            YieldFarm.TokenPolicy.tlvLen (s.mem ((d + off) + 2)) (s.mem ((d + off) + 3)) := by
          have haddr : d + (off + 2) = (d + off) + 2 := by rw [UInt64.add_assoc]
          rw [haddr]
          have h2 := YieldFarm.TokenPolicyRefines.readU16_eq_tlvType_mem s ((d + off) + 2)
          rw [h2]
          have hstep : ((d + off) + 2) + 1 = (d + off) + 3 := by
            rw [UInt64.add_assoc]
            rfl
          rw [hstep]
          rfl
        -- unfold RHS mintExtsOK on the head4 slice
        rw [hslice, hf]
        rw [ite_eq_right hsmall]
        simp [LeanSVM.loadU16, LeanSVM.rawLoadU16]
        by_cases hT : YieldFarm.TokenPolicy.tlvType (s.mem (d + off)) (s.mem (d + off + 1)) = 0
        · have ht0 : s.readU16 (d + off) = 0 := by
            apply UInt16.toNat_inj.mp
            rw [ht_eq, hT]
            rfl
          have hP : YieldFarm.TokenPolicy.mintExtsOK (n + 1)
              (s.mem (d + off) :: s.mem (d + off + 1) ::
                s.mem (d + off + 2) :: s.mem (d + off + 3) ::
                  bytesAt s d (off.toNat + 4) len.toNat) = true := by
            simp [YieldFarm.TokenPolicy.mintExtsOK, hT]
          rw [ite_eq_left ht0, ite_eq_left hP]
          rfl
        · have htne : s.readU16 (d + off) ≠ 0 := by
            intro h
            apply hT
            rw [← ht_eq, h]
            rfl
          by_cases ha : 18 ≤ YieldFarm.TokenPolicy.tlvType (s.mem (d + off)) (s.mem (d + off + 1)) ∧
              YieldFarm.TokenPolicy.tlvType (s.mem (d + off)) (s.mem (d + off + 1)) ≤ 23
          · rw [ite_eq_right htne]
            simp [LeanSVM.SolanaM.pure, LeanSVM.SolanaM.require,
              LeanSVM.rawLoadU16, YieldFarm.TokenPolicy.allowedExt,
              YieldFarm.TokenPolicy.mintExtsOK, ht_eq, hT, ha]
            have hl16 : (s.readU16 (d + (off + 2))).toNat < 2 ^ 16 := UInt16.toNat_lt _
            have hltbig : off.toNat + 4 + (s.readU16 (d + (off + 2))).toNat < 2 ^ 64 := by
              omega
            have hoff' := toNat_off_add4_l off (s.readU16 (d + (off + 2))) hltbig
            have hoffbound : (off + 4 + (s.readU16 (d + (off + 2))).toUInt64).toNat + 4 < 2 ^ 64 := by
              rw [hoff']; omega
            have hfuel' : (fuel - 1).toNat = n := by
              rw [toNat_sub_one fuel hf0]; omega
            rw [ih d len (off + 4 + (s.readU16 (d + (off + 2))).toUInt64) (fuel - 1) s
              hfuel' hLen hoffbound]
            rw [hoff']
            rw [← bytesAt_drop s d (off.toNat + 4) len.toNat (s.readU16 (d + (off + 2))).toNat]
            rw [hl_eq, hfuel']
          · rw [ite_eq_right htne]
            simp [LeanSVM.SolanaM.require, LeanSVM.SolanaM.fail,
              YieldFarm.TokenPolicy.allowedExt, YieldFarm.TokenPolicy.mintExtsOK,
              ht_eq, hT, ha]


/-- **Refinamiento del bucle `Program.mintExts`**: bajo cotas que evitan desbordamiento de
`UInt64` (`len` no llega a `2^64 - 70000` y `off + 4` no desborda), el programa monádico devuelve
`.ok () s` sii `mintExtsOK` acepta el corte de memoria `[s.mem (d+off), …]` de longitud `len - off`
(`bytesAt`), y `.err E.badMint s` en caso contrario; el estado `s` nunca cambia. -/
theorem mintExts_reads_exactly_tlv (d len off fuel : UInt64) (s : SvmState)
    (hLen : len.toNat + 70000 < 2 ^ 64)
    (hOff : off.toNat + 4 < 2 ^ 64) :
    YieldFarm.mintExts d len off fuel s =
      (if YieldFarm.TokenPolicy.mintExtsOK fuel.toNat (bytesAt s d off.toNat len.toNat)
        then .ok () s else .err YieldFarm.E.badMint s) :=
  mintExts_reads_aux fuel.toNat d len off fuel s rfl hLen hOff

/-- Instancia usada por `checkToken`: `mintExts mint.dataPtr len 166 8` con la cabecera fija. -/
theorem mintExts_166_reads_exactly_tlv (d len : UInt64) (s : SvmState)
    (hLen : len.toNat + 70000 < 2 ^ 64) :
    YieldFarm.mintExts d len 166 8 s =
      (if YieldFarm.TokenPolicy.mintExtsOK 8 (bytesAt s d 166 len.toNat)
        then .ok () s else .err YieldFarm.E.badMint s) := by
  apply mintExts_reads_exactly_tlv d len 166 8 s hLen
  decide

end YieldFarm.TokenPolicyRefines
