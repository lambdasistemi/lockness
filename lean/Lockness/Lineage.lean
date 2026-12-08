import Lockness.Types

namespace Lockness

-- A reference to one output of a transaction: the transaction id and the output's position.
structure OutRef where
  txId : Bytes
  index : Nat
  deriving DecidableEq, Repr

-- A decoded transaction body. A valid transaction spends its inputs and creates its outputs and may
-- mint the token (the quantity is read by the scheme and is abstract here). A phase-two-invalid one
-- spends only its collateral inputs and creates only its collateral return, at the index equal to
-- the number of its outputs; it mints nothing.
structure TxBody where
  inputs : List OutRef
  outputs : List TxOut
  mintsToken : Bool
  collateralInputs : List OutRef
  collateralReturn : Option TxOut
  deriving DecidableEq, Repr

-- What a transaction with this flag spends, and the output it creates at an index.
def TxBody.effectiveInputs (body : TxBody) (flag : Bool) : List OutRef :=
  if flag then body.inputs else body.collateralInputs

def TxBody.effectiveOutput (body : TxBody) (flag : Bool) (index : Nat) : Option TxOut :=
  if flag then body.outputs[index]?
  else if index = body.outputs.length then body.collateralReturn else none

-- Provider material, served by transaction id: the body bytes and the block's validity flag as
-- served. Neither field is evidence by itself.
structure ServedTx where
  body : Bytes
  valid : Bool
  deriving DecidableEq, Repr

-- The provider's answers by transaction id; an arbitrary function.
abbrev Archive := Bytes → Option ServedTx

-- The three observations a lineage scheme provides; none of them is computed from a ledger.
structure LineageScheme where
  -- The transaction id of a body.
  txHash : Bytes → Bytes
  decodeBody : Bytes → Option TxBody
  -- Whether the output carries the token.
  carries : TxOut → Bool

-- A link is checked when the archive serves the id, the served body hashes to that id and decodes.
-- The result is the served flag and the body; the flag is checked against the branch later.
def checkedBody (scheme : LineageScheme) (archive : Archive) (id : Bytes) :
    Option (Bool × TxBody) :=
  match archive id with
  | none => none
  | some served =>
    if scheme.txHash served.body = id then
      match scheme.decodeBody served.body with
      | none => none
      | some body => some (served.valid, body)
    else none

-- A reference is carrying when its link is checked, the served flag agrees with the branch the
-- index selects (an index inside the outputs is the ordinary branch, the index just after them is
-- the collateral return, any other index is refused) and the output there carries the token. The
-- result is the branch, which the agreement makes the served flag, and the body.
def carryingBody (scheme : LineageScheme) (archive : Archive) (ref : OutRef) :
    Option (Bool × TxBody) :=
  match checkedBody scheme archive ref.txId with
  | none => none
  | some (flag, body) =>
    let ordinary := decide (ref.index < body.outputs.length)
    if flag = ordinary then
      match body.effectiveOutput ordinary ref.index with
      | none => none
      | some output =>
        if scheme.carries output = true then some (flag, body) else none
    else none

-- The walk from a live output back to the mint, newest first. A mint stops it; a collateral return
-- is followed through the collateral inputs. Any failed check, zero or several carrying inputs, or
-- exhausted fuel is a refusal at the selected point, never a partial result.
def walkLineage (scheme : LineageScheme) (archive : Archive) (fuel : Nat)
    (selectedPoint : Chainpoint) (start : OutRef) : Except Refusal (List Bytes) :=
  match fuel with
  | 0 => .error (.evidenceFailure selectedPoint)
  | fuel + 1 =>
    match carryingBody scheme archive start with
    | none => .error (.evidenceFailure selectedPoint)
    | some (branch, body) =>
      if branch = true ∧ body.mintsToken = true then .ok [start.txId]
      else
        match (body.effectiveInputs branch).filter
            (fun input => (carryingBody scheme archive input).isSome) with
        | [input] =>
          match walkLineage scheme archive fuel selectedPoint input with
          | .error refusal => .error refusal
          | .ok ids => .ok (start.txId :: ids)
        | _ => .error (.evidenceFailure selectedPoint)

-- The honest chain up to the selected point, in chain order: every transaction's body bytes with
-- the ledger's validity flag, invalid ones included. Position i holds these bytes under this flag,
-- and the bytes decode to this body.
def HonestAt (scheme : LineageScheme) (honest : List (Bytes × Bool)) (i : Nat)
    (bytes : Bytes) (flag : Bool) (body : TxBody) : Prop :=
  honest[i]? = some (bytes, flag) ∧ scheme.decodeBody bytes = some body

def TxHashBinding (scheme : LineageScheme) : Prop := Function.Injective scheme.txHash

def HonestDecodes (scheme : LineageScheme) (honest : List (Bytes × Bool)) : Prop :=
  ∀ entry ∈ honest, ∃ body, scheme.decodeBody entry.1 = some body

-- The ledger rule: what a transaction spends, ordinary or collateral by its flag, is an output
-- created by an earlier transaction, an ordinary output or a collateral return by that one's flag.
def InputsEarlier (scheme : LineageScheme) (honest : List (Bytes × Bool)) : Prop :=
  ∀ i bytes flag body, HonestAt scheme honest i bytes flag body →
    ∀ ref ∈ body.effectiveInputs flag,
    ∃ j earlier flag' source, j < i ∧ HonestAt scheme honest j earlier flag' source ∧
      scheme.txHash earlier = ref.txId ∧ (source.effectiveOutput flag' ref.index).isSome

-- No output reference is spent by two different positions.
def SpentOnce (scheme : LineageScheme) (honest : List (Bytes × Bool)) : Prop :=
  ∀ i bytes flag body j other flag' source ref, HonestAt scheme honest i bytes flag body →
    HonestAt scheme honest j other flag' source → ref ∈ body.effectiveInputs flag →
    ref ∈ source.effectiveInputs flag' → i = j

-- The reference names a carrying created output of some position.
def CarryingRef (scheme : LineageScheme) (honest : List (Bytes × Bool)) (ref : OutRef) : Prop :=
  ∃ j bytes flag body output, HonestAt scheme honest j bytes flag body ∧
    scheme.txHash bytes = ref.txId ∧ body.effectiveOutput flag ref.index = some output ∧
    scheme.carries output = true

-- A position creates at most one carrying output; one that creates a carrying output either takes
-- effect as a mint, valid and minting, and spends no carrying output, or does not and spends
-- exactly one.
def OneCarrier (scheme : LineageScheme) (honest : List (Bytes × Bool)) : Prop :=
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
      ∀ other ∈ body.effectiveInputs flag, CarryingRef scheme honest other → other = ref)

def MintsAt (scheme : LineageScheme) (honest : List (Bytes × Bool)) (i : Nat) : Prop :=
  ∃ bytes body, HonestAt scheme honest i bytes true body ∧ body.mintsToken = true

-- Exactly one valid position mints the token.
def MintedOnce (scheme : LineageScheme) (honest : List (Bytes × Bool)) : Prop :=
  (∃ i, MintsAt scheme honest i) ∧ ∀ i j, MintsAt scheme honest i → MintsAt scheme honest j → i = j

-- The start is a live output: some position created it carrying the token, and no position spends it.
def LiveStart (scheme : LineageScheme) (honest : List (Bytes × Bool)) (start : OutRef) : Prop :=
  ∃ i bytes flag body output, HonestAt scheme honest i bytes flag body ∧
    scheme.txHash bytes = start.txId ∧ body.effectiveOutput flag start.index = some output ∧
    scheme.carries output = true ∧
    ∀ j other flag' source, HonestAt scheme honest j other flag' source →
      start ∉ source.effectiveInputs flag'

def MintsToken (scheme : LineageScheme) (entry : Bytes × Bool) : Prop :=
  entry.2 = true ∧ ∃ body, scheme.decodeBody entry.1 = some body ∧ body.mintsToken = true

-- A relevant transaction is one whose effective outputs include the token, valid or not.
def Relevant (scheme : LineageScheme) (entry : Bytes × Bool) : Prop :=
  ∃ body, scheme.decodeBody entry.1 = some body ∧
    ∃ k : Nat, ∃ output, body.effectiveOutput entry.2 k = some output ∧ scheme.carries output = true

def LineageCompleteness
    (walk : LineageScheme → Archive → Nat → Chainpoint → OutRef → Except Refusal (List Bytes)) :
    Prop :=
  ∀ scheme archive fuel selectedPoint start honest ids,
    TxHashBinding scheme → HonestDecodes scheme honest → InputsEarlier scheme honest →
    SpentOnce scheme honest → OneCarrier scheme honest → MintedOnce scheme honest →
    LiveStart scheme honest start →
    walk scheme archive fuel selectedPoint start = .ok ids →
    (∀ id, id ∈ ids ↔ ∃ entry ∈ honest, scheme.txHash entry.1 = id ∧ Relevant scheme entry) ∧
    (∃ mint ∈ honest, ids.getLast? = some (scheme.txHash mint.1) ∧ MintsToken scheme mint) ∧
    ids.Nodup

end Lockness
