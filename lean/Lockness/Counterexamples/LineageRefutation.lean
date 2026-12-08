import Lockness.Counterexamples.LineageFixtures

namespace Lockness.Counterexamples.LineageExamples
open AppExamples

-- The link check without the body hash: a served body is accepted under any id.
def checkedBodyUnhashed (scheme : LineageScheme) (archive : Archive) (id : Bytes) :
    Option (Bool × TxBody) :=
  match archive id with
  | none => none
  | some served =>
    match scheme.decodeBody served.body with
    | none => none
    | some body => some (served.valid, body)

def carryingBodyUnhashed (scheme : LineageScheme) (archive : Archive) (ref : OutRef) :
    Option (Bool × TxBody) :=
  match checkedBodyUnhashed scheme archive ref.txId with
  | none => none
  | some (flag, body) =>
    let ordinary := decide (ref.index < body.outputs.length)
    if flag = ordinary then
      match body.effectiveOutput ordinary ref.index with
      | none => none
      | some output =>
        if scheme.carries output = true then some (flag, body) else none
    else none

-- The walk with the unchecked link and nothing else changed.
def walkUnhashed (scheme : LineageScheme) (archive : Archive) (fuel : Nat)
    (selectedPoint : Chainpoint) (start : OutRef) : Except Refusal (List Bytes) :=
  match fuel with
  | 0 => .error (.evidenceFailure selectedPoint)
  | fuel + 1 =>
    match carryingBodyUnhashed scheme archive start with
    | none => .error (.evidenceFailure selectedPoint)
    | some (branch, body) =>
      if branch = true ∧ body.mintsToken = true then .ok [start.txId]
      else
        match (body.effectiveInputs branch).filter
            (fun input => (carryingBodyUnhashed scheme archive input).isSome) with
        | [input] =>
          match walkUnhashed scheme archive fuel selectedPoint input with
          | .error refusal => .error refusal
          | .ok ids => .ok (start.txId :: ids)
        | _ => .error (.evidenceFailure selectedPoint)

-- The walk that stops where the provider says the history is complete, a provider-chosen id,
-- instead of at the mint, and nothing else changed.
def walkStoppingAt (claimed : Bytes) (scheme : LineageScheme) (archive : Archive) (fuel : Nat)
    (selectedPoint : Chainpoint) (start : OutRef) : Except Refusal (List Bytes) :=
  match fuel with
  | 0 => .error (.evidenceFailure selectedPoint)
  | fuel + 1 =>
    match carryingBody scheme archive start with
    | none => .error (.evidenceFailure selectedPoint)
    | some (branch, body) =>
      if (branch = true ∧ body.mintsToken = true) ∨ start.txId = claimed then .ok [start.txId]
      else
        match (body.effectiveInputs branch).filter
            (fun input => (carryingBody scheme archive input).isSome) with
        | [input] =>
          match walkStoppingAt claimed scheme archive fuel selectedPoint input with
          | .error refusal => .error refusal
          | .ok ids => .ok (start.txId :: ids)
        | _ => .error (.evidenceFailure selectedPoint)

-- The provider's claim in the counterexample: the history is complete at the first transfer.
def claimedId : Bytes := idOf 2

-- Any walk that accepts an id list missing the mint, for a chain the premises describe, is not
-- complete: the mint is a valid honest transaction that outputs the token.
theorem missing_relevant_refutes_completeness
    (walk : LineageScheme → Archive → Nat → Chainpoint → OutRef → Except Refusal (List Bytes))
    (archive : Archive) (fuel : Nat) (ids : List Bytes)
    (accepted : walk scheme archive fuel selected start = .ok ids) (absent : idOf 1 ∉ ids) :
    ¬ LineageCompleteness walk := by
  intro complete
  obtain ⟨binding, decodes, earlier, once, carrier, minted, live⟩ := premises_inhabited
  have result := complete scheme archive fuel selected start honest ids binding decodes earlier
    once carrier minted live accepted
  exact absurd ((result.1 (idOf 1)).2 ⟨([1], true), by decide, by decide,
    mintBody, by decide, 0, token, by decide, by decide⟩) absent

-- Any walk that accepts an id list containing a transaction that outputs no token, for a chain the
-- premises describe, is not complete.
theorem irrelevant_included_refutes_completeness
    (walk : LineageScheme → Archive → Nat → Chainpoint → OutRef → Except Refusal (List Bytes))
    (archive : Archive) (fuel : Nat) (ids : List Bytes)
    (accepted : walk scheme archive fuel selected start = .ok ids) (included : idOf 3 ∈ ids) :
    ¬ LineageCompleteness walk := by
  intro complete
  obtain ⟨binding, decodes, earlier, once, carrier, minted, live⟩ := premises_inhabited
  have result := complete scheme archive fuel selected start honest ids binding decodes earlier
    once carrier minted live accepted
  obtain ⟨entry, member, hash, body, decoded, k, output, found, carries⟩ :=
    (result.1 (idOf 3)).1 included
  simp only [honest, List.mem_cons, List.not_mem_nil, or_false] at member
  rcases member with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
  all_goals first
    | (exfalso; revert hash; decide)
    | (simp [scheme, bodies] at decoded
       subst body
       simp [irrelevantBody, TxBody.effectiveOutput, plain, token, scheme] at found carries
       subst carries
       rcases k with _ | k <;> simp at found)

-- The unchecked body hash: the provider serves a forged mint under the second transfer's id.
theorem unchecked_body_hash_refutes_completeness
    (walk : LineageScheme → Archive → Nat → Chainpoint → OutRef → Except Refusal (List Bytes))
    (accepted : walk scheme substitutedArchive 5 selected start = .ok [idOf 6, idOf 10, idOf 4]) :
    ¬ LineageCompleteness walk :=
  missing_relevant_refutes_completeness walk substitutedArchive 5 _ accepted (by decide)

-- Stopping on the provider's claim: the walk ends at the first transfer, missing the mint.
theorem stop_on_claim_refutes_completeness
    (walk : LineageScheme → Archive → Nat → Chainpoint → OutRef → Except Refusal (List Bytes))
    (accepted : walk scheme honestArchive 5 selected start =
      .ok [idOf 6, idOf 10, idOf 4, claimedId]) :
    ¬ LineageCompleteness walk :=
  missing_relevant_refutes_completeness walk honestArchive 5 _ accepted (by decide)

-- The carrying check of the followed output removed: with the first transfer withheld the walk
-- follows the irrelevant transaction to the mint.
theorem unchecked_carrying_refutes_completeness
    (walk : LineageScheme → Archive → Nat → Chainpoint → OutRef → Except Refusal (List Bytes))
    (accepted : walk scheme withheldArchive 5 selected start =
      .ok [idOf 6, idOf 10, idOf 4, idOf 3, idOf 1]) :
    ¬ LineageCompleteness walk :=
  irrelevant_included_refutes_completeness walk withheldArchive 5 _ accepted (by decide)

-- Fuel exhaustion accepted as the prefix gathered so far: the walk ends before the mint.
theorem partial_fuel_refutes_completeness
    (walk : LineageScheme → Archive → Nat → Chainpoint → OutRef → Except Refusal (List Bytes))
    (accepted : walk scheme honestArchive 3 selected start =
      .ok [idOf 6, idOf 10, idOf 4, idOf 2]) :
    ¬ LineageCompleteness walk :=
  missing_relevant_refutes_completeness walk honestArchive 3 _ accepted (by decide)

-- The served flag alone picks the branch: the provider serves the second transfer as invalid, and
-- the walk follows its collateral input to a forged mint instead of its transfer input.
theorem served_flag_branch_refutes_completeness
    (walk : LineageScheme → Archive → Nat → Chainpoint → OutRef → Except Refusal (List Bytes))
    (accepted : walk scheme invalidFlagArchive 5 selected start =
      .ok [idOf 6, idOf 10, idOf 4, idOf 9]) :
    ¬ LineageCompleteness walk :=
  missing_relevant_refutes_completeness walk invalidFlagArchive 5 _ accepted (by decide)

-- The index branch ignored: a collateral return is followed through the ordinary inputs, which
-- here name a forged mint.
theorem ordinary_inputs_refute_completeness
    (walk : LineageScheme → Archive → Nat → Chainpoint → OutRef → Except Refusal (List Bytes))
    (accepted : walk scheme forgedAvailableArchive 5 selected start =
      .ok [idOf 6, idOf 10, idOf 9]) :
    ¬ LineageCompleteness walk :=
  missing_relevant_refutes_completeness walk forgedAvailableArchive 5 _ accepted (by decide)

end Lockness.Counterexamples.LineageExamples
