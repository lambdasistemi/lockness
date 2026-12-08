import Lockness.Lineage
import Lockness.Chain

namespace Lockness

-- A transaction id with the branch the walk verified it on: true is the ordinary branch (a valid
-- transaction, followed through its inputs), false the collateral branch (an invalid one,
-- followed through its collateral inputs). The same id met on the other branch is another item.
abbrev FrontierItem := Bytes × Bool

-- The checked ids a walk entered (a mint is entered, its inputs are not followed) and the frontier
-- items it met and did not enter.
structure GraphWalk where
  visited : List Bytes
  reached : List FrontierItem
  deriving DecidableEq, Repr

-- What the walk learns from one reference. The link check and the branch rule are the lineage
-- slice's: the id is served, the served body hashes to it and decodes (checkedBody), the index
-- selects the branch (an index inside the outputs the ordinary one, the index just after them the
-- collateral return, any other index is refused), and the served validity flag must agree with
-- that branch, for every reference, whether or not its output carries the token. An output that
-- does not carry the token is not followed.
inductive RefCheck where
  | failed
  | plain
  | carrying (branch : Bool) (body : TxBody)
  deriving DecidableEq

def checkRef (scheme : LineageScheme) (archive : Archive) (ref : OutRef) : RefCheck :=
  match checkedBody scheme archive ref.txId with
  | none => .failed
  | some (flag, body) =>
    let ordinary := decide (ref.index < body.outputs.length)
    if flag = ordinary then
      match body.effectiveOutput ordinary ref.index with
      | none => .failed
      | some output =>
        if scheme.carries output = true then .carrying ordinary body else .plain
    else .failed

-- The branch a reference is verified on in an archive, when it is carrying there.
def refBranch (scheme : LineageScheme) (archive : Archive) (ref : OutRef) : Option Bool :=
  match checkRef scheme archive ref with
  | .carrying branch _ => some branch
  | _ => none

-- The walk over a work list of references, each with whether it must carry the token (a start
-- must; an input that does not carry is not followed). Every reference is a checked link and
-- costs one unit of fuel. A failed check or exhausted fuel is a refusal at the selected point.
-- At a carrying reference the walk stops when `stop id branch` holds, recording the item without
-- entering it, and at a valid transaction that mints the token, entering it without following its
-- inputs; otherwise it enters the id and follows every effective input.
def walkSteps (scheme : LineageScheme) (archive : Archive) (selectedPoint : Chainpoint)
    (stop : Bytes → Bool → Bool) :
    Nat → List (OutRef × Bool) → GraphWalk → Except Refusal GraphWalk
  | _, [], walk => .ok walk
  | 0, _ :: _, _ => .error (.evidenceFailure selectedPoint)
  | fuel + 1, (ref, mustCarry) :: rest, walk =>
    match checkRef scheme archive ref with
    | .failed => .error (.evidenceFailure selectedPoint)
    | .plain =>
      if mustCarry = true then .error (.evidenceFailure selectedPoint)
      else walkSteps scheme archive selectedPoint stop fuel rest walk
    | .carrying branch body =>
      if stop ref.txId branch = true then
        walkSteps scheme archive selectedPoint stop fuel rest
          { walk with reached := walk.reached ++ [(ref.txId, branch)] }
      else if branch = true ∧ body.mintsToken = true then
        walkSteps scheme archive selectedPoint stop fuel rest
          { walk with visited := walk.visited ++ [ref.txId] }
      else
        walkSteps scheme archive selectedPoint stop fuel
          ((body.effectiveInputs branch).map (fun input => (input, false)) ++ rest)
          { walk with visited := walk.visited ++ [ref.txId] }

def walkGraph (scheme : LineageScheme) (archive : Archive) (fuel : Nat)
    (selectedPoint : Chainpoint) (stop : Bytes → Bool → Bool) (starts : List OutRef) :
    Except Refusal GraphWalk :=
  walkSteps scheme archive selectedPoint stop fuel (starts.map fun start => (start, true))
    ⟨[], []⟩

-- The walk to the mints: nothing stops it but a mint.
def walkToMints (scheme : LineageScheme) (archive : Archive) (fuel : Nat)
    (selectedPoint : Chainpoint) (starts : List OutRef) : Except Refusal GraphWalk :=
  walkGraph scheme archive fuel selectedPoint (fun _ _ => false) starts

-- The walk to the terminal's frontier: it stops at a carrying reference whose id and branch are
-- items of the frontier list the terminal holds, never at a provider's statement.
def walkToFrontier (scheme : LineageScheme) (archive : Archive) (fuel : Nat)
    (selectedPoint : Chainpoint) (frontier : List FrontierItem) (starts : List OutRef) :
    Except Refusal GraphWalk :=
  walkGraph scheme archive fuel selectedPoint
    (fun id branch => decide ((id, branch) ∈ frontier)) starts

-- The cache: each frontier item with the state derived behind it, here the ids behind the item,
-- which the walk to the mints from that item produced.
abbrev Cache := List (FrontierItem × List Bytes)

-- The ids the cache holds behind an item: those of every entry for it, none when it has none.
def cachedIds (cache : Cache) (item : FrontierItem) : List Bytes :=
  (cache.filter fun entry => decide (entry.1 = item)).flatMap Prod.snd

-- What a terminal knows after a frontier walk: the ids it walked and, for each frontier item the
-- walk reached, the ids its cache holds behind it.
def knownIds (cache : Cache) (walk : GraphWalk) : List Bytes :=
  walk.visited ++ walk.reached.flatMap (cachedIds cache)

-- A cache entry was built by a walk to the mints in the archive of the session that built it,
-- from a reference to the item's id on the item's branch.
def EntryBuilt (scheme : LineageScheme) (built : Archive) (entry : FrontierItem × List Bytes) :
    Prop :=
  ∃ ref fuel point walk, ref.txId = entry.1.1 ∧ refBranch scheme built ref = some entry.1.2 ∧
    walkToMints scheme built fuel point [ref] = .ok walk ∧ walk.visited = entry.2

-- Every entry of the cache was.
def CacheBuilt (scheme : LineageScheme) (built : Archive) (cache : Cache) : Prop :=
  ∀ entry ∈ cache, EntryBuilt scheme built entry

-- Every entry for an item the walk reached was; the others may be stale or from another branch.
def ReachedBuilt (scheme : LineageScheme) (built : Archive) (cache : Cache) (walk : GraphWalk) :
    Prop :=
  ∀ entry ∈ cache, entry.1 ∈ walk.reached → EntryBuilt scheme built entry

abbrev FrontierWalk := LineageScheme → Archive → Nat → Chainpoint → List FrontierItem →
  List OutRef → Except Refusal GraphWalk

-- Two archives: now, and the one of the session that built the cache, possibly another provider's.
-- The walk to the frontier is the terminal's, and its frontier is the cache's items.
def FrontierWalkEquivalence (toFrontier : FrontierWalk) : Prop :=
  ∀ scheme now built fuel fuel' point cache starts full part,
    TxHashBinding scheme →
    walkToMints scheme now fuel point starts = .ok full →
    toFrontier scheme now fuel' point (cache.map Prod.fst) starts = .ok part →
    ReachedBuilt scheme built cache part →
    ∀ id, id ∈ full.visited ↔ id ∈ knownIds cache part

-- A point is certain at selection when it sits at position i of the canonical branch with more than
-- k points after it, k the security parameter.
def Certain (k : Nat) (chain : Chain) (point : Chainpoint) : Prop :=
  ∃ i ∈ List.range (tip chain).length, (tip chain)[i]? = some point ∧ i + k < (tip chain).length

instance (k : Nat) (chain : Chain) (point : Chainpoint) : Decidable (Certain k chain point) := by
  unfold Certain; infer_instance

def CertainSurvivesRollback : Prop :=
  ∀ (k depth : Nat) (fork : Branch) (chain : Chain) (point : Chainpoint),
    Certain k chain point → depth ≤ k → canonical point (rollback depth fork chain)

-- A cached item is certain when the block point it was verified in is.
def CertainItem (k : Nat) (blockOf : FrontierItem → Option Chainpoint) (chain : Chain)
    (item : FrontierItem) : Prop :=
  ∃ point, blockOf item = some point ∧ Certain k chain point

def CertainItemSurvivesRollback : Prop :=
  ∀ (k depth : Nat) (fork : Branch) (chain : Chain) blockOf (item : FrontierItem),
    CertainItem k blockOf chain item → depth ≤ k →
    ∃ point, blockOf item = some point ∧ canonical point (rollback depth fork chain)

-- Reconciliation after a walk: the entries whose item the walk reached are kept, the rest are
-- dropped with their state.
def reconcile (cache : Cache) (walk : GraphWalk) : Cache :=
  cache.filter fun entry => decide (entry.1 ∈ walk.reached)

def ProbableReconciliation (rec : Cache → GraphWalk → Cache) : Prop :=
  ∀ scheme now built fuel fuel' point cache starts full part,
    TxHashBinding scheme →
    walkToMints scheme now fuel point starts = .ok full →
    walkToFrontier scheme now fuel' point (cache.map Prod.fst) starts = .ok part →
    ReachedBuilt scheme built cache part →
    (∀ entry ∈ rec cache part, entry.1 ∈ part.reached) ∧
    ∀ id, id ∈ full.visited ↔ id ∈ part.visited ∨ ∃ entry ∈ rec cache part, id ∈ entry.2

end Lockness
