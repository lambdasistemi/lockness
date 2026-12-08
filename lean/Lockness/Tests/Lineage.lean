import Lockness.LineageProofs
import Lockness.Counterexamples.LineageRefutation
import Lockness.Counterexamples.VerdictFixtures

namespace Lockness.Tests.Lineage
open Counterexamples Counterexamples.AppExamples Counterexamples.VerdictExamples
open Counterexamples.LineageExamples

-- Released declarations and signatures.
example (txId : Bytes) (index : Nat) : OutRef := ⟨txId, index⟩
example (ref : OutRef) : Bytes × Nat := (ref.txId, ref.index)
example (inputs : List OutRef) (outputs : List TxOut) (mintsToken : Bool)
    (collateralInputs : List OutRef) (collateralReturn : Option TxOut) : TxBody :=
  ⟨inputs, outputs, mintsToken, collateralInputs, collateralReturn⟩
example (body : TxBody) :
    List OutRef × List TxOut × Bool × List OutRef × Option TxOut :=
  (body.inputs, body.outputs, body.mintsToken, body.collateralInputs, body.collateralReturn)
example : TxBody → Bool → List OutRef := TxBody.effectiveInputs
example : TxBody → Bool → Nat → Option TxOut := TxBody.effectiveOutput
example (body : Bytes) (valid : Bool) : ServedTx := ⟨body, valid⟩
example (served : ServedTx) : Bytes × Bool := (served.body, served.valid)
example : Archive = (Bytes → Option ServedTx) := rfl
example (txHash : Bytes → Bytes) (decodeBody : Bytes → Option TxBody) (carries : TxOut → Bool) :
    LineageScheme := ⟨txHash, decodeBody, carries⟩
example (scheme : LineageScheme) :
    (Bytes → Bytes) × (Bytes → Option TxBody) × (TxOut → Bool) :=
  (scheme.txHash, scheme.decodeBody, scheme.carries)
example : LineageScheme → Archive → Bytes → Option (Bool × TxBody) := checkedBody
example : LineageScheme → Archive → OutRef → Option (Bool × TxBody) := carryingBody
example : LineageScheme → Archive → Nat → Chainpoint → OutRef → Except Refusal (List Bytes) :=
  walkLineage

-- The effective inputs and outputs: a valid transaction's own, an invalid one's collateral.
example (body : TxBody) : body.effectiveInputs true = body.inputs := rfl
example (body : TxBody) : body.effectiveInputs false = body.collateralInputs := rfl
example (body : TxBody) (k : Nat) : body.effectiveOutput true k = body.outputs[k]? := rfl
example : collateralBody.effectiveOutput false 1 = some token := by decide
example : collateralBody.effectiveOutput false 0 = none := by decide
example : collateralBody.effectiveOutput false 2 = none := by decide
example : collateralBody.effectiveOutput true 1 = none := by decide

-- Ruled definitions, ascribed in full so that any change to one fails here.
example (scheme : LineageScheme) (honest : List (Bytes × Bool)) (i : Nat) (bytes : Bytes)
    (flag : Bool) (body : TxBody) :
    HonestAt scheme honest i bytes flag body ↔
      honest[i]? = some (bytes, flag) ∧ scheme.decodeBody bytes = some body := Iff.rfl
example (scheme : LineageScheme) : TxHashBinding scheme ↔ Function.Injective scheme.txHash := Iff.rfl
example (scheme : LineageScheme) (honest : List (Bytes × Bool)) :
    HonestDecodes scheme honest ↔ ∀ entry ∈ honest, ∃ body, scheme.decodeBody entry.1 = some body :=
  Iff.rfl
example (scheme : LineageScheme) (honest : List (Bytes × Bool)) :
    InputsEarlier scheme honest ↔
      ∀ i bytes flag body, HonestAt scheme honest i bytes flag body →
        ∀ ref ∈ body.effectiveInputs flag,
        ∃ j earlier flag' source, j < i ∧ HonestAt scheme honest j earlier flag' source ∧
          scheme.txHash earlier = ref.txId ∧ (source.effectiveOutput flag' ref.index).isSome :=
  Iff.rfl
example (scheme : LineageScheme) (honest : List (Bytes × Bool)) :
    SpentOnce scheme honest ↔
      ∀ i bytes flag body j other flag' source ref, HonestAt scheme honest i bytes flag body →
        HonestAt scheme honest j other flag' source → ref ∈ body.effectiveInputs flag →
        ref ∈ source.effectiveInputs flag' → i = j := Iff.rfl
example (scheme : LineageScheme) (honest : List (Bytes × Bool)) (ref : OutRef) :
    CarryingRef scheme honest ref ↔
      ∃ j bytes flag body output, HonestAt scheme honest j bytes flag body ∧
        scheme.txHash bytes = ref.txId ∧ body.effectiveOutput flag ref.index = some output ∧
        scheme.carries output = true := Iff.rfl
example (scheme : LineageScheme) (honest : List (Bytes × Bool)) :
    OneCarrier scheme honest ↔
      (∀ i bytes flag body, HonestAt scheme honest i bytes flag body →
        ∀ (k k' : Nat) output output', body.effectiveOutput flag k = some output →
          body.effectiveOutput flag k' = some output' → scheme.carries output = true →
          scheme.carries output' = true → k = k') ∧
      ∀ i bytes flag body, HonestAt scheme honest i bytes flag body →
        (∃ k : Nat, ∃ output, body.effectiveOutput flag k = some output ∧
          scheme.carries output = true) →
        ((flag = true ∧ body.mintsToken = true) ∧
          ∀ ref ∈ body.effectiveInputs flag, ¬ CarryingRef scheme honest ref) ∨
        (¬ (flag = true ∧ body.mintsToken = true) ∧
          ∃ ref ∈ body.effectiveInputs flag, CarryingRef scheme honest ref ∧
          ∀ other ∈ body.effectiveInputs flag, CarryingRef scheme honest other → other = ref) :=
  Iff.rfl
example (scheme : LineageScheme) (honest : List (Bytes × Bool)) :
    MintedOnce scheme honest ↔
      (∃ i, ∃ bytes body, HonestAt scheme honest i bytes true body ∧ body.mintsToken = true) ∧
      ∀ i j, MintsAt scheme honest i → MintsAt scheme honest j → i = j := Iff.rfl
example (scheme : LineageScheme) (honest : List (Bytes × Bool)) (start : OutRef) :
    LiveStart scheme honest start ↔
      ∃ i bytes flag body output, HonestAt scheme honest i bytes flag body ∧
        scheme.txHash bytes = start.txId ∧ body.effectiveOutput flag start.index = some output ∧
        scheme.carries output = true ∧
        ∀ j other flag' source, HonestAt scheme honest j other flag' source →
          start ∉ source.effectiveInputs flag' := Iff.rfl
example (scheme : LineageScheme) (entry : Bytes × Bool) :
    MintsToken scheme entry ↔
      entry.2 = true ∧ ∃ body, scheme.decodeBody entry.1 = some body ∧ body.mintsToken = true :=
  Iff.rfl
example (scheme : LineageScheme) (entry : Bytes × Bool) :
    Relevant scheme entry ↔
      ∃ body, scheme.decodeBody entry.1 = some body ∧
        ∃ k : Nat, ∃ output, body.effectiveOutput entry.2 k = some output ∧
          scheme.carries output = true := Iff.rfl
example (walk : LineageScheme → Archive → Nat → Chainpoint → OutRef → Except Refusal (List Bytes)) :
    LineageCompleteness walk ↔
      ∀ scheme archive fuel selectedPoint start honest ids,
        TxHashBinding scheme → HonestDecodes scheme honest → InputsEarlier scheme honest →
        SpentOnce scheme honest → OneCarrier scheme honest → MintedOnce scheme honest →
        LiveStart scheme honest start →
        walk scheme archive fuel selectedPoint start = .ok ids →
        (∀ id, id ∈ ids ↔ ∃ entry ∈ honest, scheme.txHash entry.1 = id ∧ Relevant scheme entry) ∧
        (∃ mint ∈ honest, ids.getLast? = some (scheme.txHash mint.1) ∧ MintsToken scheme mint) ∧
        ids.Nodup := Iff.rfl

-- The statement, proved for the production walk.
example : LineageCompleteness walkLineage := walk_lineage_complete

-- The expected result is read from the fixture's honest chain, then pinned by hand.
example : expectedIds = [idOf 6, idOf 10, idOf 4, idOf 2, idOf 1] := by decide
-- The fixture has more than one relevant transaction, an irrelevant one, an invalid one that
-- outputs the token only as an ordinary output, and an invalid one that moves it by collateral.
example : (honest.filter relevantBytes).length = 5 := by decide
example : relevantBytes ([3], true) = false := by decide
example : relevantBytes ([5], false) = false ∧ (scheme.decodeBody [5]).isSome = true := by decide
example : relevantBytes ([10], false) = true := by decide

-- The honest walk: the relevant transactions, newest first, through the collateral return, ending
-- at the mint.
example : walkLineage scheme honestArchive 5 selected start = .ok expectedIds := by decide
example : walkLineage scheme honestArchive 6 selected start = .ok expectedIds := by decide
example : walkLineage scheme honestArchive 100 selected start = .ok expectedIds := by decide
example : walkLineage scheme honestArchive 5 selected collateralStart =
    .ok [idOf 10, idOf 4, idOf 2, idOf 1] := by decide
example : expectedIds.Nodup := by decide
example : idOf 3 ∉ expectedIds ∧ idOf 5 ∉ expectedIds ∧ idOf 0 ∉ expectedIds := by decide

-- The link checks, one refusal each, at the selected point.
def refused : Except Refusal (List Bytes) := .error (.evidenceFailure selected)
-- Not fetched: the id is not served.
example : walkLineage scheme honestArchive 5 selected (ref 99 0) = refused := by decide
-- The served body does not hash to the id it was fetched by.
example : walkLineage scheme substitutedArchive 5 selected start = refused := by decide
-- The served flag disagrees with the branch the index selects, both ways.
example : walkLineage scheme invalidFlagArchive 5 selected start = refused := by decide
example : walkLineage scheme flagTrueArchive 5 selected start = refused := by decide
-- The body does not decode.
example : walkLineage scheme undecodableArchive 5 selected (ref 200 0) = refused := by decide
-- The followed output does not carry the token, or there is no such output: an index past the
-- collateral return is refused too.
example : walkLineage scheme honestArchive 5 selected (ref 3 0) = refused := by decide
example : walkLineage scheme honestArchive 5 selected (ref 6 5) = refused := by decide
example : walkLineage scheme honestArchive 5 selected (ref 10 2) = refused := by decide
example : walkLineage scheme honestArchive 5 selected (ref 10 0) = refused := by decide
-- No carrying input, and a withheld one.
example : walkLineage scheme extendedArchive 5 selected noCarryingStart = refused := by decide
example : walkLineage scheme withheldArchive 5 selected start = refused := by decide
-- Several carrying inputs.
example : walkLineage scheme extendedArchive 5 selected twoCarryingStart = refused := by decide
-- Fuel exhausted before the mint: a refusal, never the prefix gathered so far.
example : walkLineage scheme honestArchive 4 selected start = refused := by decide
example : walkLineage scheme honestArchive 0 selected start = refused := by decide
-- The refusal names the selected point it was asked about.
example : walkLineage scheme honestArchive 0 otherPoint start =
    .error (.evidenceFailure otherPoint) := by decide

-- The counterexamples evaluate: each variant accepts a result that misses a relevant transaction,
-- where the production walk refuses or returns the full history.
example : walkUnhashed scheme substitutedArchive 5 selected start =
    .ok [idOf 6, idOf 10, idOf 4] := by decide
example : walkStoppingAt claimedId scheme honestArchive 5 selected start =
    .ok [idOf 6, idOf 10, idOf 4, claimedId] := by decide
example : walkLineage scheme honestArchive 5 selected start ≠
    .ok [idOf 6, idOf 10, idOf 4, claimedId] := by decide
example : ¬ LineageCompleteness walkUnhashed :=
  unchecked_body_hash_refutes_completeness walkUnhashed (by decide)
example : ¬ LineageCompleteness (walkStoppingAt claimedId) :=
  stop_on_claim_refutes_completeness (walkStoppingAt claimedId) (by decide)

-- The variants are the production walk with one edit: on every honest archive they agree with it,
-- so the refutations come from the edit and from nothing else.
example : walkUnhashed scheme honestArchive 5 selected start =
    walkLineage scheme honestArchive 5 selected start := by decide
example : walkStoppingAt [] scheme honestArchive 5 selected start =
    walkLineage scheme honestArchive 5 selected start := by decide

end Lockness.Tests.Lineage
