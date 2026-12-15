import Kit
import YieldFarm.TokenPolicy

/-!
# YieldFarm: el programa on-chain

Una granja de yield farming para Solana escrita en Lean 4 y compilada a sBPF v3 con
[lean-svm](https://github.com/aeyakovenko/lean-svm) a través de
[lean-solana-kit](https://github.com/Lean-Client/lean-solana-kit).

Deriva de la *reference farm* de Lean Client (`Lean-Client/lean-proofs/farm`, Apache-2.0; ver `NOTICE`):
conserva su contabilidad (un acumulador de recompensa por unidad en punto fijo `1/(2^64-1)`), sus
comprobaciones de tokens y de vaults, y su salida sin aritmética de recompensas, y añade lo que el plan pide:
**retiro parcial** (`Withdraw`, que liquida las recompensas en vez de perderlas) y **`Harvest`**, una
actualización permisionless del calendario de recompensas.

Cualquiera abre una granja depositando el presupuesto completo de recompensas (`rate * (end - start)`); desde
entonces nadie tiene poder sobre ella: no hay owner, no hay pausa, no hay comisión, ningún parámetro cambia.

Dos cuentas de token custodian los fondos: el *stake vault* y el *reward vault*, ambos propiedad de la
autoridad PDA `["farm", farm, bump]` de este programa: sólo el programa puede firmar por ella.

## Cuentas

Farm (propiedad del programa, 152 bytes, la crea quien la abre):

    [0..8]     magic "YFARM001"      [8]        bump de la autoridad
    [16..48]   stake vault           [48..80]   reward vault
    [80..88]   rate (unidades de recompensa por slot)   [88..96] start   [96..104] end
    [104..112] reservado (0)
    [112..120] last: slot hasta el que está contabilizado el calendario (start ≤ last ≤ end)
    [120..136] acc: recompensa por unidad en stake, dos palabras: [120..128] fracción (en unidades de
               1/(2^64-1)) y [128..136] parte entera
    [136..144] total en stake        [144..152] paid (recompensas pagadas)

Position (propiedad del programa, 104 bytes, la crea el usuario):

    [0..8]    magic "YFPOS001"      [8..40]  farm      [40..72]  owner
    [72..80]  amount (stake)        [80..96] mark (acc en la última liquidación: fracción, entera)
    [96..104] rewards liquidadas y no pagadas

## Instrucciones (tag = primer byte de los datos)

Todas salvo `Harvest` toman ocho cuentas distintas (ninguna repetida).

    0 InitializeFarm [0, bump u8, rate u64, start u64, end u64]   (26 bytes)
        farm (S, W), funder (S), cuenta de token del funder (W), reward vault (W), reward mint,
        autoridad, token program de la recompensa, stake vault
    1 Deposit        [1, amount u64]                              (9 bytes)
        farm (W), position (W; S si es nueva), user (S), cuenta de stake del usuario (W),
        stake vault (W), stake mint, autoridad (sin uso), token program del stake
    2 Withdraw       [2, amount u64]                              (9 bytes)
        farm (W), position (W), user (S), cuenta de stake del usuario (W), stake vault (W),
        stake mint, autoridad, token program del stake
    3 Harvest        [3]                                          (1 byte)
        farm (W)   — una sola cuenta (o las ocho de cualquier otra instrucción, usando sólo la primera)
    4 ClaimRewards   [4]                                          (1 byte)
        farm (W), position (W), user (S), cuenta de recompensa del usuario (W), reward vault (W),
        reward mint, autoridad, token program de la recompensa
    5 EmergencyExit  [5]                                          (1 byte)
        como Withdraw; devuelve todo el stake sin tocar la contabilidad de recompensas
        (las recompensas no liquidadas se pierden)

## Contabilidad

Con `S = 2^64 - 1`, llevar el calendario hasta un slot suma `⌊r·S/total⌋ / S` a `acc`, donde `r` es lo
liberado desde la última actualización; una posición gana `⌊amount·(acc − mark)/S⌋`. Todo redondeo es a
favor del vault. Lo liberado mientras nadie está en stake no es de nadie y se queda en el reward vault.
El modelo matemático y sus teoremas (proporcionalidad, no doble cobro, solvencia, recompensas acotadas,
salida garantizada) están en `YieldFarm/Model.lean` y `YieldFarm/Theorems.lean`.
-/

open LeanSVM Kit LeanSVM.CPI LeanSVM.Math

namespace YieldFarm

/-! ## Constantes -/

abbrev farmMagic : UInt64 := 0x3130304d52414659  -- "YFARM001"
abbrev posMagic  : UInt64 := 0x313030534f504659  -- "YFPOS001"
abbrev tagAuth   : UInt32 := 0x6d726166          -- "farm"

abbrev farmSize : UInt64 := 152
abbrev posSize  : UInt64 := 104

/-- Punto fijo del acumulador: su fracción cuenta unidades de `1 / accScale`. -/
abbrev accScale : UInt64 := 0xFFFFFFFFFFFFFFFF

abbrev fBump        : UInt64 := 8
abbrev fStakeVault  : UInt64 := 16
abbrev fRewardVault : UInt64 := 48
abbrev fRate        : UInt64 := 80
abbrev fStart       : UInt64 := 88
abbrev fEnd         : UInt64 := 96
abbrev fSpare       : UInt64 := 104
abbrev fLast        : UInt64 := 112
abbrev fAcc         : UInt64 := 120
abbrev fAccW        : UInt64 := 128
abbrev fTotal       : UInt64 := 136
abbrev fPaid        : UInt64 := 144

abbrev pFarm    : UInt64 := 8
abbrev pOwner   : UInt64 := 40
abbrev pAmount  : UInt64 := 72
abbrev pMark    : UInt64 := 80
abbrev pMarkW   : UInt64 := 88
abbrev pRewards : UInt64 := 96

/- Errores propios del programa (`Custom(n)`). -/
namespace E
abbrev wrongVault   : UInt64 := 1   -- el vault pasado no es el de la granja
abbrev wrongFarm    : UInt64 := 2   -- la posición es de otra granja
abbrev wrongOwner   : UInt64 := 3   -- la posición es de otro usuario
abbrev badSchedule  : UInt64 := 4   -- InitializeFarm: start pasado, end ≤ start o presupuesto 0
abbrev badVault     : UInt64 := 5   -- InitializeFarm: un vault no es una cuenta de token limpia de la autoridad
abbrev authSigned   : UInt64 := 6   -- InitializeFarm: la autoridad firmó la transacción
abbrev badMint      : UInt64 := 7   -- mint Token-2022 con una extensión no permitida
abbrev notOwner     : UInt64 := 8   -- la cuenta de token de origen no es del firmante
abbrev overWithdraw : UInt64 := 9   -- Withdraw: más de lo que hay en stake
end E

/-! ## Comprobaciones -/

/-- Una granja abierta de este programa, escribible. -/
@[noinline] def checkFarm (farm : AccountView) (progId : Ptr) : SolanaM Unit := do
  requireWritable farm
  requireOwner farm progId Err.illegalOwner
  SolanaM.require ((← AccountView.dataLen farm) == farmSize) Err.invalidAccountData
  SolanaM.require ((← AccountView.readDataU64 farm 0) == farmMagic) Err.uninitializedAccount

/-- Una cuenta escribible de este programa con el tamaño de una posición. -/
@[inline] def checkPosAccount (pos : AccountView) (progId : Ptr) : SolanaM Unit := do
  requireWritable pos
  requireOwner pos progId Err.illegalOwner
  SolanaM.require ((← AccountView.dataLen pos) == posSize) Err.invalidAccountData

/-- Una posición de esta granja que pertenece al usuario, que firmó. -/
@[noinline] def checkPos (pos farm user : AccountView) (progId : Ptr) : SolanaM Unit := do
  checkPosAccount pos progId
  SolanaM.require ((← AccountView.readDataU64 pos 0) == posMagic) Err.uninitializedAccount
  requireKey farm (pos.dataPtr + pFarm) E.wrongFarm
  requireKey user (pos.dataPtr + pOwner) E.wrongOwner
  requireSigner user

/-- Qué token program nombran los 32 bytes en `p`: 1 SPL Token, 2 Token-2022, 0 ninguno. -/
@[noinline] def tokenKind (p : Ptr) : SolanaM UInt64 := do
  let w0 ← loadU64 p 0
  let w1 ← loadU64 p 8
  let w2 ← loadU64 p 16
  let w3 ← loadU64 p 24
  if w0 == TOKEN_PROG_W0 && w1 == TOKEN_PROG_W1 && w2 == TOKEN_PROG_W2 && w3 == TOKEN_PROG_W3 then return 1
  else if w0 == TOKEN_2022_W0 && w1 == TOKEN_2022_W1 && w2 == TOKEN_2022_W2 && w3 == TOKEN_2022_W3 then return 2
  else return 0

/-- Las extensiones de un mint Token-2022 (tipo u16, longitud u16, valor) desde `off`: todas deben ser de
tipo 18 a 23 (metadatos y grupos, sin papel en una transferencia). Como mucho `fuel` entradas. -/
def mintExts (d : Ptr) (len off fuel : UInt64) : SolanaM Unit := do
  if h : fuel = 0 then
    SolanaM.fail E.badMint
  else if len < off + 4 then
    return ()
  else
    let t ← loadU16 d off
    if t == 0 then
      return ()
    else
      SolanaM.require (YieldFarm.TokenPolicy.allowedExt t.toNat) E.badMint
      let l ← loadU16 d (off + 2)
      mintExts d len (off + 4 + l.toUInt64) (fuel - 1)
termination_by fuel.toNat
decreasing_by
  have h1 : (1 : UInt64).toNat = 1 := rfl
  have hpos : 0 < fuel.toNat := by
    have hne : fuel.toNat ≠ 0 := fun hz => h (UInt64.toNat_inj.mp (by rw [hz]; rfl))
    omega
  change (fuel - 1).toNat < fuel.toNat
  rw [UInt64.toNat_sub_of_le, h1]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [h1]; omega)

/-- El token program de una transferencia y el mint que mueve: SPL Token o Token-2022, y un mint cuyas
extensiones son todas de las seis permitidas. Cada instrucción que transfiere lo comprueba. -/
@[noinline] def checkToken (tokProg mint : AccountView) : SolanaM Unit := do
  SolanaM.require ((← tokenKind tokProg.keyPtr) != 0) Err.incorrectProgramId
  mintExts mint.dataPtr (← AccountView.dataLen mint) 166 8

/-- Un vault al abrir: cuenta de token de SPL Token o Token-2022 (165 bytes, o 170 con sólo la extensión
immutable-owner), inicializada, no congelada, de la autoridad, sin delegado, sin close authority y no nativa. -/
@[noinline] def checkVault (vault auth : AccountView) : SolanaM Unit := do
  SolanaM.require ((← tokenKind vault.ownerPtr) != 0) E.badVault
  if (← AccountView.dataLen vault) != 165 then
    SolanaM.require ((← AccountView.dataLen vault) == 170) E.badVault
    SolanaM.require ((← AccountView.readDataU8 vault 165) == 2) E.badVault
    SolanaM.require ((← AccountView.readDataU32 vault 166) == 7) E.badVault
  requireKey auth (vault.dataPtr + 32) E.badVault
  SolanaM.require ((← AccountView.readDataU32 vault 72) == 0) E.badVault
  SolanaM.require ((← AccountView.readDataU8 vault 108) == 1) E.badVault
  SolanaM.require ((← AccountView.readDataU32 vault 109) == 0) E.badVault
  SolanaM.require ((← AccountView.readDataU32 vault 129) == 0) E.badVault

/-- La cuenta a la que se paga o de la que se toma mide al menos 165 bytes: no es un registro del programa. -/
@[inline] def checkTokenAccount (acc : AccountView) : SolanaM Unit := do
  SolanaM.require ((← AccountView.dataLen acc) >= 165) Err.invalidAccountData

/-! ## El calendario de recompensas -/

/-- El slot del sysvar Clock. -/
@[inline] def clockSlot : SolanaM UInt64 := do
  let buf ← stackAlloc 40
  let _ ← getClock buf
  loadU64 buf 0

/-- El calendario de la granja en `d` llevado hasta el slot `now`: nuevos `last` y `acc` (fracción, entera).
Hasta `t = min now end`. Sin nadie en stake el tiempo pasa y su recompensa no es de nadie. Si no, se liberó
`r = rate·(t − last)` y `acc` sube `⌊r·S/total⌋ / S`. (Modelo: `Model.accrue`.) -/
@[noinline] def accrue (d : Ptr) (now : UInt64) : SolanaM (UInt64 × UInt64 × UInt64) := do
  let rate ← loadU64 d fRate
  let endSlot ← loadU64 d fEnd
  let last ← loadU64 d fLast
  let accF ← loadU64 d fAcc
  let accW ← loadU64 d fAccW
  let total ← loadU64 d fTotal
  let t := if now < endSlot then now else endSlot
  if t <= last then
    return (last, accF, accW)
  else if total == 0 then
    return (t, accF, accW)
  else
    let r ← checkedMul64 rate (t - last)
    let f ← mulDiv64 (r % total) accScale total
    let w ← checkedAdd64 accW (r / total)
    if f >= accScale - accF then
      let w' ← checkedAdd64 w 1
      return (t, f - (accScale - accF), w')
    else
      return (t, accF + f, w)

/-- Recompensas liquidadas de la posición en `p` cuando `acc` subió desde su mark:
`rewards + ⌊amount·(acc − mark)/S⌋`. (Modelo: `Model.settle`.) -/
@[noinline] def settle (p : Ptr) (accF accW : UInt64) : SolanaM UInt64 := do
  let amount ← loadU64 p pAmount
  let markF ← loadU64 p pMark
  let markW ← loadU64 p pMarkW
  let rewards ← loadU64 p pRewards
  let d ← checkedSub64 accW markW
  let d' ← checkedSub64 d (if accF >= markF then 0 else 1)
  let whole ← checkedMul64 amount d'
  let frac ← mulDiv64 amount (if accF >= markF then accF - markF else accScale - (markF - accF)) accScale
  checkedAdd64 rewards (← checkedAdd64 whole frac)

/-- Guarda en la granja el calendario actualizado. -/
@[inline] def storeSchedule (d : Ptr) (last accF accW : UInt64) : SolanaM Unit := do
  storeU64 d fLast last
  storeU64 d fAcc accF
  storeU64 d fAccW accW

/-! ## Instrucciones -/

/-- 0 · InitializeFarm: abre una granja y la financia con todo su presupuesto. -/
@[noinline] def initializeFarm (farm funder funderTok rewardVault rewardMint auth tokProg stakeVault : AccountView)
    (progId ixPtr : Ptr) : SolanaM Unit := do
  requireSigner farm
  requireWritable farm
  requireOwner farm progId Err.illegalOwner
  SolanaM.require ((← AccountView.dataLen farm) == farmSize) Err.invalidAccountData
  SolanaM.require ((← AccountView.readDataU64 farm 0) == 0) Err.accountAlreadyInitialized
  requireSigner funder
  checkTokenAccount funderTok
  requireKey funder (funderTok.dataPtr + 32) E.notOwner
  -- sólo este programa puede firmar por la autoridad: no firmó la transacción, y la transferencia firmada
  -- de 0 al final sólo tiene éxito si las semillas la derivan
  SolanaM.require (!(← AccountView.isSigner auth)) E.authSigned
  checkToken tokProg rewardMint
  checkVault stakeVault auth
  checkVault rewardVault auth
  requireDistinct stakeVault rewardVault E.badVault
  let bump ← loadU8 ixPtr 1
  let rate ← loadU64 ixPtr 2
  let start ← loadU64 ixPtr 10
  let endSlot ← loadU64 ixPtr 18
  let dec ← AccountView.readDataU8 rewardMint 44
  let now ← clockSlot
  SolanaM.require (now <= start && start < endSlot) E.badSchedule
  let budget ← checkedMul64 rate (endSlot - start)
  SolanaM.require (budget != 0) E.badSchedule
  let d := farm.dataPtr
  storeU64 d 0 farmMagic
  storeU64 d fBump bump.toUInt64
  copyKey (d + fStakeVault) stakeVault.keyPtr
  copyKey (d + fRewardVault) rewardVault.keyPtr
  storeU64 d fRate rate
  storeU64 d fStart start
  storeU64 d fEnd endSlot
  storeU64 d fSpare 0
  storeU64 d fLast start
  storeU64 d fAcc 0
  storeU64 d fAccW 0
  storeU64 d fTotal 0
  storeU64 d fPaid 0
  tokenTransferChecked tokProg funderTok rewardMint rewardVault funder budget dec
  tokenTransferCheckedSigned tokProg rewardVault rewardMint funderTok auth 0 dec tagAuth farm.keyPtr bump

/-- La posición de un Deposit: una nueva (magic 0) debe firmar; una existente debe ser de esta granja y del
usuario. Devuelve 1 si es nueva. -/
@[noinline] def depositPos (pos farm user : AccountView) (progId : Ptr) : SolanaM UInt64 := do
  checkPosAccount pos progId
  if (← AccountView.readDataU64 pos 0) == 0 then
    requireSigner pos
    requireSigner user
    return 1
  else
    checkPos pos farm user progId
    return 0

@[inline] def priorAmount (isNew : UInt64) (p : Ptr) : SolanaM UInt64 :=
  if isNew != 0 then pure 0 else loadU64 p pAmount

@[inline] def priorRewards (isNew : UInt64) (p : Ptr) (accF accW : UInt64) : SolanaM UInt64 :=
  if isNew != 0 then pure 0 else settle p accF accW

/-- 1 · Deposit: actualiza el calendario, liquida la posición y toma `amount` del usuario al stake vault.
(Modelo: `Model.deposit`.) -/
@[noinline] def deposit (farm pos user userTok vault mint tokProg : AccountView) (progId : Ptr)
    (amount : UInt64) : SolanaM Unit := do
  checkFarm farm progId
  let d := farm.dataPtr
  requireKey vault (d + fStakeVault) E.wrongVault
  checkTokenAccount userTok
  requireKey user (userTok.dataPtr + 32) E.notOwner
  checkToken tokProg mint
  let isNew ← depositPos pos farm user progId
  let total ← loadU64 d fTotal
  let dec ← AccountView.readDataU8 mint 44
  let now ← clockSlot
  let (last', accF', accW') ← accrue d now
  let a ← priorAmount isNew pos.dataPtr
  let rewards' ← priorRewards isNew pos.dataPtr accF' accW'
  let a' ← checkedAdd64 a amount
  let total' ← checkedAdd64 total amount
  storeSchedule d last' accF' accW'
  storeU64 d fTotal total'
  let p := pos.dataPtr
  storeU64 p 0 posMagic
  copyKey (p + pFarm) farm.keyPtr
  copyKey (p + pOwner) user.keyPtr
  storeU64 p pAmount a'
  storeU64 p pMark accF'
  storeU64 p pMarkW accW'
  storeU64 p pRewards rewards'
  tokenTransferChecked tokProg userTok mint vault user amount dec

/-- 2 · Withdraw: actualiza el calendario, liquida las recompensas de la posición (se conservan, no se
pierden) y devuelve `amount ≤ stake` desde el stake vault. (Modelo: `Model.withdraw`.) -/
@[noinline] def withdraw (farm pos user userTok vault mint auth tokProg : AccountView) (progId : Ptr)
    (amount : UInt64) : SolanaM Unit := do
  checkFarm farm progId
  let d := farm.dataPtr
  requireKey vault (d + fStakeVault) E.wrongVault
  checkTokenAccount userTok
  checkToken tokProg mint
  checkPos pos farm user progId
  let p := pos.dataPtr
  let a ← loadU64 p pAmount
  SolanaM.require (amount <= a) E.overWithdraw
  let bump ← loadU8 d fBump
  let total ← loadU64 d fTotal
  let dec ← AccountView.readDataU8 mint 44
  let now ← clockSlot
  let (last', accF', accW') ← accrue d now
  let rewards' ← settle p accF' accW'
  let total' ← checkedSub64 total amount
  storeSchedule d last' accF' accW'
  storeU64 d fTotal total'
  storeU64 p pAmount (a - amount)
  storeU64 p pMark accF'
  storeU64 p pMarkW accW'
  storeU64 p pRewards rewards'
  tokenTransferCheckedSigned tokProg vault mint userTok auth amount dec tagAuth farm.keyPtr bump

/-- 3 · Harvest: lleva el calendario de la granja hasta ahora. Permisionless; no mueve tokens ni cambia lo
que nadie tiene en stake. (Modelo: `Model.harvest`.) -/
@[noinline] def harvest (farm : AccountView) (progId : Ptr) : SolanaM Unit := do
  checkFarm farm progId
  let d := farm.dataPtr
  let now ← clockSlot
  let (last', accF', accW') ← accrue d now
  storeSchedule d last' accF' accW'

/-- 4 · ClaimRewards: actualiza el calendario y paga a la posición lo que se le debe desde el reward vault.
(Modelo: `Model.claim`.) -/
@[noinline] def claimRewards (farm pos user userTok vault mint auth tokProg : AccountView) (progId : Ptr) :
    SolanaM Unit := do
  checkFarm farm progId
  let d := farm.dataPtr
  requireKey vault (d + fRewardVault) E.wrongVault
  checkTokenAccount userTok
  checkToken tokProg mint
  checkPos pos farm user progId
  let p := pos.dataPtr
  let bump ← loadU8 d fBump
  let paid ← loadU64 d fPaid
  let dec ← AccountView.readDataU8 mint 44
  let now ← clockSlot
  let (last', accF', accW') ← accrue d now
  let due ← settle p accF' accW'
  let paid' ← checkedAdd64 paid due
  storeSchedule d last' accF' accW'
  storeU64 d fPaid paid'
  storeU64 p pMark accF'
  storeU64 p pMarkW accW'
  storeU64 p pRewards 0
  tokenTransferCheckedSigned tokProg vault mint userTok auth due dec tagAuth farm.keyPtr bump

/-- 5 · EmergencyExit: devuelve todo el stake. No lee del estado de recompensas más que el total en stake ni
calcula nada salvo `total − amount`: un fallo en la lógica de recompensas no puede bloquearla.
(Modelo: `Model.emergencyExit`.) -/
@[noinline] def emergencyExit (farm pos user userTok vault mint auth tokProg : AccountView) (progId : Ptr) :
    SolanaM Unit := do
  checkFarm farm progId
  let d := farm.dataPtr
  requireKey vault (d + fStakeVault) E.wrongVault
  checkTokenAccount userTok
  checkToken tokProg mint
  checkPos pos farm user progId
  let p := pos.dataPtr
  let a ← loadU64 p pAmount
  let bump ← loadU8 d fBump
  let total ← loadU64 d fTotal
  let dec ← AccountView.readDataU8 mint 44
  let total' ← checkedSub64 total a
  storeU64 d fTotal total'
  storeU64 p pAmount 0
  tokenTransferCheckedSigned tokProg vault mint userTok auth a dec tagAuth farm.keyPtr bump

/-! ## Entrypoint -/

/-- Con una sola cuenta, la única instrucción es `Harvest`. -/
@[noinline] def entryHarvest (input : Ptr) : SolanaM Unit := do
  let (a0, ix, progId) ← Input.parseStrict1 input
  SolanaM.require (ix.len == 1) Err.invalidInstructionData
  SolanaM.require ((← loadU8 ix.ptr 0) == 3) Err.invalidInstructionData
  harvest a0 progId

def entrypoint (input : Ptr) : SolanaM Unit := do
  if (← Input.numAccounts input) == 1 then
    entryHarvest input
  else
    let (a0, a1, a2, a3, a4, a5, a6, a7, ix, progId) ← Input.parseStrict8 input
    SolanaM.require (ix.len >= 1) Err.invalidInstructionData
    let op ← loadU8 ix.ptr 0
    if op == 0 then
      SolanaM.require (ix.len == 26) Err.invalidInstructionData
      initializeFarm a0 a1 a2 a3 a4 a5 a6 a7 progId ix.ptr
    else if op == 1 then
      SolanaM.require (ix.len == 9) Err.invalidInstructionData
      deposit a0 a1 a2 a3 a4 a5 a7 progId (← loadU64 ix.ptr 1)
    else if op == 2 then
      SolanaM.require (ix.len == 9) Err.invalidInstructionData
      withdraw a0 a1 a2 a3 a4 a5 a6 a7 progId (← loadU64 ix.ptr 1)
    else if op == 3 then
      SolanaM.require (ix.len == 1) Err.invalidInstructionData
      harvest a0 progId
    else if op == 4 then
      SolanaM.require (ix.len == 1) Err.invalidInstructionData
      claimRewards a0 a1 a2 a3 a4 a5 a6 a7 progId
    else if op == 5 then
      SolanaM.require (ix.len == 1) Err.invalidInstructionData
      emergencyExit a0 a1 a2 a3 a4 a5 a6 a7 progId
    else
      SolanaM.fail Err.invalidInstructionData

end YieldFarm
