import Lockness.Lineage
import Lockness.Counterexamples.AppFixtures

namespace Lockness.Counterexamples.LineageExamples
open AppExamples

-- Fixture encodings, not proposed ones: a transaction's bytes are one byte, its id is that byte
-- behind 170, an output that carries the token is [1] and any other output is [0].
def plain : TxOut := [0]
def token : TxOut := [1]
def idOf (n : UInt8) : Bytes := [170, n]
def ref (n : UInt8) (k : Nat) : OutRef := ⟨idOf n, k⟩

-- The honest bodies; the last three are offered by tests only. A body with no collateral has none.
def fundingBody : TxBody := ⟨[], [plain, plain], false, [], none⟩
def mintBody : TxBody := ⟨[ref 0 0], [token, plain], true, [], none⟩
def firstBody : TxBody := ⟨[ref 1 0], [token], false, [], none⟩
def irrelevantBody : TxBody := ⟨[ref 1 1], [plain], false, [], none⟩
def secondBody : TxBody := ⟨[ref 2 0, ref 3 0], [token, plain], false, [ref 9 0], none⟩
-- Invalid: its ordinary outputs never exist and it creates no collateral return.
def conflictBody : TxBody := ⟨[ref 2 0], [token], false, [], none⟩
-- Invalid: it spends the second transfer's carrying output as collateral and creates the token in
-- its collateral return, at index 1, the number of its outputs. Its ordinary input, a forged mint's
-- output, is not spent; neither is the collateral input of the valid second transfer.
def collateralBody : TxBody := ⟨[ref 9 0], [plain], false, [ref 4 0], some token⟩
def thirdBody : TxBody := ⟨[ref 10 1], [token], false, [], none⟩
-- Not on the honest chain: a body spending two carrying outputs, a body spending none, and a mint
-- the ledger never saw.
def twoCarryingBody : TxBody := ⟨[ref 1 0, ref 2 0], [token], false, [], none⟩
def noCarryingBody : TxBody := ⟨[ref 0 1], [token], false, [], none⟩
def forgedMintBody : TxBody := ⟨[], [token], true, [], none⟩

def bodies : List (Bytes × TxBody) :=
  [([0], fundingBody), ([1], mintBody), ([2], firstBody), ([3], irrelevantBody),
   ([4], secondBody), ([5], conflictBody), ([6], thirdBody), ([7], twoCarryingBody),
   ([8], noCarryingBody), ([9], forgedMintBody), ([10], collateralBody)]

def scheme : LineageScheme :=
  ⟨fun bytes => 170 :: bytes,
   fun bytes => (bodies.find? fun entry => decide (entry.1 = bytes)).map fun entry => entry.2,
   fun output => decide (output = token)⟩

-- The honest chain up to the selected point: a funding transaction, the mint, two transfers, an
-- irrelevant transaction, the second transfer, an invalid transaction that creates nothing, an
-- invalid one that moves the token through its collateral return, and the live third transfer.
def honest : List (Bytes × Bool) :=
  [([0], true), ([1], true), ([2], true), ([3], true), ([4], true), ([5], false), ([10], false),
   ([6], true)]
def start : OutRef := ref 6 0
-- The collateral return of the invalid transaction, followed on its own.
def collateralStart : OutRef := ref 10 1

-- The relevant transactions read from the honest chain alone, newest first, and never computed by
-- the walk: those whose effective outputs include a carrying one.
def relevantBytes (entry : Bytes × Bool) : Bool :=
  (scheme.decodeBody entry.1).any fun body =>
    (List.range (body.outputs.length + 1)).any fun k =>
      (body.effectiveOutput entry.2 k).any scheme.carries
def expectedIds : List Bytes :=
  ((honest.filter relevantBytes).map fun entry => scheme.txHash entry.1).reverse

-- The honest provider serves every honest transaction with the ledger's flag.
def honestArchive : Archive := fun id =>
  (honest.find? fun entry => decide (scheme.txHash entry.1 = id)).map fun entry =>
    ⟨entry.1, entry.2⟩

def withServed (archive : Archive) (id : Bytes) (served : Option ServedTx) : Archive :=
  fun query => if query = id then served else archive query

-- Every way the provider can depart from the honest archive.
def forgedAvailableArchive : Archive := withServed honestArchive (idOf 9) (some ⟨[9], true⟩)
def invalidFlagArchive : Archive := withServed forgedAvailableArchive (idOf 4) (some ⟨[4], false⟩)
def flagTrueArchive : Archive := withServed honestArchive (idOf 10) (some ⟨[10], true⟩)
def withheldArchive : Archive := withServed honestArchive (idOf 2) none
def substitutedArchive : Archive := withServed honestArchive (idOf 4) (some ⟨[9], true⟩)
def undecodableArchive : Archive := withServed honestArchive (idOf 200) (some ⟨[200], true⟩)
def extendedArchive : Archive :=
  withServed (withServed honestArchive (idOf 7) (some ⟨[7], true⟩)) (idOf 8) (some ⟨[8], true⟩)

def twoCarryingStart : OutRef := ref 7 0
def noCarryingStart : OutRef := ref 8 0

-- One honest position, spelled out: the finite extent of every premise.
structure Entry where
  position : Nat
  bytes : Bytes
  flag : Bool
  body : TxBody
  deriving DecidableEq

def entries : List Entry :=
  [⟨0, [0], true, fundingBody⟩, ⟨1, [1], true, mintBody⟩, ⟨2, [2], true, firstBody⟩,
   ⟨3, [3], true, irrelevantBody⟩, ⟨4, [4], true, secondBody⟩, ⟨5, [5], false, conflictBody⟩,
   ⟨6, [10], false, collateralBody⟩, ⟨7, [6], true, thirdBody⟩]

theorem at_iff {i : Nat} {bytes : Bytes} {flag : Bool} {body : TxBody} :
    HonestAt scheme honest i bytes flag body ↔ ⟨i, bytes, flag, body⟩ ∈ entries := by
  constructor
  · rintro ⟨placed, decodes⟩
    rcases i with _ | _ | _ | _ | _ | _ | _ | _ | i
    all_goals simp [honest] at placed
    all_goals obtain ⟨rfl, rfl⟩ := placed
    all_goals simp [scheme, bodies] at decodes
    all_goals subst body
    all_goals decide
  · intro member
    simp only [entries, List.mem_cons, List.not_mem_nil, or_false, Entry.mk.injEq] at member
    rcases member with ⟨rfl, rfl, rfl, rfl⟩ | ⟨rfl, rfl, rfl, rfl⟩ | ⟨rfl, rfl, rfl, rfl⟩ |
      ⟨rfl, rfl, rfl, rfl⟩ | ⟨rfl, rfl, rfl, rfl⟩ | ⟨rfl, rfl, rfl, rfl⟩ |
      ⟨rfl, rfl, rfl, rfl⟩ | ⟨rfl, rfl, rfl, rfl⟩
    all_goals exact ⟨by decide, by decide⟩

-- An effective output exists only at an index up to the number of outputs.
theorem effective_output_le {body : TxBody} {flag : Bool} {k : Nat} {output : TxOut}
    (found : body.effectiveOutput flag k = some output) : k ≤ body.outputs.length := by
  unfold TxBody.effectiveOutput at found
  cases flag
  · simp only [Bool.false_eq_true, ↓reduceIte] at found
    split at found
    · omega
    · simp at found
  · simp only [↓reduceIte] at found
    exact Nat.le_of_lt (List.getElem?_eq_some_iff.mp found).1

-- A reference is carrying when some position created a carrying output under it.
def carryingRefB (ref : OutRef) : Bool :=
  entries.any fun entry =>
    decide (scheme.txHash entry.bytes = ref.txId) &&
      (entry.body.effectiveOutput entry.flag ref.index).any scheme.carries

theorem carrying_ref_iff {ref : OutRef} :
    CarryingRef scheme honest ref ↔ carryingRefB ref = true := by
  constructor
  · rintro ⟨j, bytes, flag, body, output, placed, hash, found, carries⟩
    simp only [carryingRefB, List.any_eq_true, Bool.and_eq_true, decide_eq_true_eq]
    exact ⟨⟨j, bytes, flag, body⟩, at_iff.mp placed, hash, by simp [found, carries]⟩
  · intro carrying
    simp only [carryingRefB, List.any_eq_true, Bool.and_eq_true, decide_eq_true_eq] at carrying
    obtain ⟨⟨j, bytes, flag, body⟩, member, hash, found⟩ := carrying
    cases output : body.effectiveOutput flag ref.index with
    | none => simp [output] at found
    | some output' =>
      simp only [output, Option.any_some] at found
      exact ⟨j, bytes, flag, body, output', at_iff.mpr member, hash, output, found⟩

-- The premises of LineageCompleteness are jointly inhabited by the fixture: transfers after the
-- mint, an irrelevant transaction, a funding transaction, an invalid one that creates nothing and
-- an invalid one that moves the token through its collateral return.
theorem premises_inhabited :
    TxHashBinding scheme ∧ HonestDecodes scheme honest ∧ InputsEarlier scheme honest ∧
    SpentOnce scheme honest ∧ OneCarrier scheme honest ∧ MintedOnce scheme honest ∧
    LiveStart scheme honest start := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro first second equal
    simpa [scheme] using equal
  · intro entry member
    simp only [honest, List.mem_cons, List.not_mem_nil, or_false] at member
    rcases member with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
    all_goals simp [scheme, bodies]
  · intro i bytes flag body placed ref member
    have key : ∀ entry ∈ entries, ∀ ref ∈ entry.body.effectiveInputs entry.flag,
        ∃ earlier ∈ entries, earlier.position < entry.position ∧
          scheme.txHash earlier.bytes = ref.txId ∧
          (earlier.body.effectiveOutput earlier.flag ref.index).isSome = true := by decide
    obtain ⟨⟨j, earlier, flag', source⟩, found, less, hash, range⟩ :=
      key ⟨i, bytes, flag, body⟩ (at_iff.mp placed) ref member
    exact ⟨j, earlier, flag', source, less, at_iff.mpr found, hash, range⟩
  · intro i bytes flag body j other flag' source ref placed placed' member member'
    have key : ∀ entry ∈ entries, ∀ entry' ∈ entries, ∀ ref ∈ entry.body.effectiveInputs entry.flag,
        ref ∈ entry'.body.effectiveInputs entry'.flag → entry.position = entry'.position := by
      decide
    exact key ⟨i, bytes, flag, body⟩ (at_iff.mp placed) ⟨j, other, flag', source⟩
      (at_iff.mp placed') ref member member'
  · refine ⟨?_, ?_⟩
    · intro i bytes flag body placed k k' output output' first second carries carries'
      have key : ∀ entry ∈ entries, ∀ k ≤ entry.body.outputs.length,
          ∀ k' ≤ entry.body.outputs.length,
          (entry.body.effectiveOutput entry.flag k).any scheme.carries = true →
          (entry.body.effectiveOutput entry.flag k').any scheme.carries = true → k = k' := by
        decide
      exact key ⟨i, bytes, flag, body⟩ (at_iff.mp placed) k (effective_output_le first)
        k' (effective_output_le second) (by simp [first, carries]) (by simp [second, carries'])
    · intro i bytes flag body placed ⟨k, output, found, carries⟩
      have key : ∀ entry ∈ entries,
          (∃ k ≤ entry.body.outputs.length,
            (entry.body.effectiveOutput entry.flag k).any scheme.carries = true) →
          ((entry.flag = true ∧ entry.body.mintsToken = true) ∧
            ∀ ref ∈ entry.body.effectiveInputs entry.flag, carryingRefB ref = false) ∨
          (¬ (entry.flag = true ∧ entry.body.mintsToken = true) ∧
            ∃ ref ∈ entry.body.effectiveInputs entry.flag, carryingRefB ref = true ∧
              ∀ other ∈ entry.body.effectiveInputs entry.flag, carryingRefB other = true →
                other = ref) := by decide
      have present : ∃ k ≤ body.outputs.length,
          (body.effectiveOutput flag k).any scheme.carries = true :=
        ⟨k, effective_output_le found, by simp [found, carries]⟩
      rcases key ⟨i, bytes, flag, body⟩ (at_iff.mp placed) present with ⟨mints, none⟩ |
        ⟨mints, ref, member, carrying, unique⟩
      · exact .inl ⟨mints, fun ref member carrying =>
          absurd (carrying_ref_iff.mp carrying) (by simp [none ref member])⟩
      · exact .inr ⟨mints, ref, member, carrying_ref_iff.mpr carrying,
          fun other member carrying => unique other member (carrying_ref_iff.mp carrying)⟩
  · refine ⟨⟨1, [1], mintBody, at_iff.mpr (by decide) |> fun h => h, rfl⟩, ?_⟩
    rintro i j ⟨bytes, body, placed, mints⟩ ⟨bytes', body', placed', mints'⟩
    have key : ∀ entry ∈ entries, entry.flag = true → entry.body.mintsToken = true →
        entry.position = 1 := by decide
    exact (key ⟨i, bytes, true, body⟩ (at_iff.mp placed) rfl mints).trans
      (key ⟨j, bytes', true, body'⟩ (at_iff.mp placed') rfl mints').symm
  · refine ⟨7, [6], true, thirdBody, token, at_iff.mpr (by decide), rfl, rfl, rfl, ?_⟩
    intro j other flag' source placed
    have key : ∀ entry ∈ entries, start ∉ entry.body.effectiveInputs entry.flag := by decide
    exact key ⟨j, other, flag', source⟩ (at_iff.mp placed)

end Lockness.Counterexamples.LineageExamples
