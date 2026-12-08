import Lockness.FrontierProofs
import Lockness.Counterexamples.FrontierRefutation

namespace Lockness.Tests.Frontier
open Counterexamples Counterexamples.AppExamples Counterexamples.FrontierExamples

-- The frontier walk over the fixture, read once by evaluation.
theorem part_walk :
    walkToFrontier scheme currentArchive fuel selected frontier starts = .ok partWalk := by decide

-- Released declarations and signatures.
example (visited : List Bytes) (reached : List (Bytes × Bool)) : GraphWalk := ⟨visited, reached⟩
example (walk : GraphWalk) : List Bytes × List (Bytes × Bool) := (walk.visited, walk.reached)
example : FrontierItem = (Bytes × Bool) := rfl
example : LineageScheme → Archive → OutRef → RefCheck := checkRef
example : LineageScheme → Archive → Nat → Chainpoint → (Bytes → Bool → Bool) → List OutRef →
    Except Refusal GraphWalk := walkGraph
example : LineageScheme → Archive → Nat → Chainpoint → List OutRef → Except Refusal GraphWalk :=
  walkToMints
example : LineageScheme → Archive → Nat → Chainpoint → List FrontierItem → List OutRef →
    Except Refusal GraphWalk := walkToFrontier
example : Cache = List (FrontierItem × List Bytes) := rfl
example : Cache → GraphWalk → Cache := reconcile
example : Cache → GraphWalk → List Bytes := knownIds

-- Ruled definitions, ascribed in full so that any change to a definition fails here.
example (scheme : LineageScheme) (archive : Archive) (fuel : Nat) (selectedPoint : Chainpoint)
    (starts : List OutRef) :
    walkToMints scheme archive fuel selectedPoint starts =
      walkGraph scheme archive fuel selectedPoint (fun _ _ => false) starts := rfl
example (scheme : LineageScheme) (archive : Archive) (fuel : Nat) (selectedPoint : Chainpoint)
    (frontier : List FrontierItem) (starts : List OutRef) :
    walkToFrontier scheme archive fuel selectedPoint frontier starts =
      walkGraph scheme archive fuel selectedPoint
        (fun id branch => decide ((id, branch) ∈ frontier)) starts := rfl
example (cache : Cache) (item : FrontierItem) :
    cachedIds cache item = (cache.filter fun entry => decide (entry.1 = item)).flatMap Prod.snd :=
  rfl
example (cache : Cache) (walk : GraphWalk) :
    knownIds cache walk = walk.visited ++ walk.reached.flatMap (cachedIds cache) := rfl
example (scheme : LineageScheme) (built : Archive) (entry : FrontierItem × List Bytes) :
    EntryBuilt scheme built entry ↔
      ∃ ref fuel point walk, ref.txId = entry.1.1 ∧
        refBranch scheme built ref = some entry.1.2 ∧
        walkToMints scheme built fuel point [ref] = .ok walk ∧ walk.visited = entry.2 := Iff.rfl
example (scheme : LineageScheme) (built : Archive) (cache : Cache) :
    CacheBuilt scheme built cache ↔ ∀ entry ∈ cache, EntryBuilt scheme built entry := Iff.rfl
example (scheme : LineageScheme) (built : Archive) (cache : Cache) (walk : GraphWalk) :
    ReachedBuilt scheme built cache walk ↔
      ∀ entry ∈ cache, entry.1 ∈ walk.reached → EntryBuilt scheme built entry := Iff.rfl
example (toFrontier : FrontierWalk) :
    FrontierWalkEquivalence toFrontier ↔
      ∀ scheme now built fuel fuel' point cache starts full part,
        TxHashBinding scheme →
        walkToMints scheme now fuel point starts = .ok full →
        toFrontier scheme now fuel' point (cache.map Prod.fst) starts = .ok part →
        ReachedBuilt scheme built cache part →
        ∀ id, id ∈ full.visited ↔ id ∈ knownIds cache part := Iff.rfl
example (k : Nat) (chain : Chain) (point : Chainpoint) :
    Certain k chain point ↔
      ∃ i ∈ List.range (tip chain).length, (tip chain)[i]? = some point ∧
        i + k < (tip chain).length := Iff.rfl
example : CertainSurvivesRollback ↔
    ∀ (k depth : Nat) (fork : Branch) (chain : Chain) (point : Chainpoint),
      Certain k chain point → depth ≤ k → canonical point (rollback depth fork chain) := Iff.rfl
example (k : Nat) (blockOf : FrontierItem → Option Chainpoint) (chain : Chain)
    (item : FrontierItem) :
    CertainItem k blockOf chain item ↔ ∃ point, blockOf item = some point ∧ Certain k chain point :=
  Iff.rfl
example : CertainItemSurvivesRollback ↔
    ∀ (k depth : Nat) (fork : Branch) (chain : Chain) blockOf (item : FrontierItem),
      CertainItem k blockOf chain item → depth ≤ k →
      ∃ point, blockOf item = some point ∧ canonical point (rollback depth fork chain) := Iff.rfl
example (cache : Cache) (walk : GraphWalk) :
    reconcile cache walk = cache.filter fun entry => decide (entry.1 ∈ walk.reached) := rfl
example (rec : Cache → GraphWalk → Cache) :
    ProbableReconciliation rec ↔
      ∀ scheme now built fuel fuel' point cache starts full part,
        TxHashBinding scheme →
        walkToMints scheme now fuel point starts = .ok full →
        walkToFrontier scheme now fuel' point (cache.map Prod.fst) starts = .ok part →
        ReachedBuilt scheme built cache part →
        (∀ entry ∈ rec cache part, entry.1 ∈ part.reached) ∧
        ∀ id, id ∈ full.visited ↔ id ∈ part.visited ∨ ∃ entry ∈ rec cache part, id ∈ entry.2 :=
  Iff.rfl

-- The statements, proved for the production definitions.
example : FrontierWalkEquivalence walkToFrontier := frontier_walk_equivalence
example : CertainSurvivesRollback := certain_survives_rollback
example : CertainItemSurvivesRollback := certain_item_survives_rollback
example : ProbableReconciliation reconcile := probable_reconciliation
example (cache : Cache) (walk : GraphWalk) (entry : FrontierItem × List Bytes) :
    entry ∈ reconcile cache walk ↔ entry ∈ cache ∧ entry.1 ∈ walk.reached :=
  reconcile_keeps_exactly_reached cache walk entry

-- Every premise is inhabited: the guarantee applied to the fixture, whose cache has one reached
-- item and two unreached ones and whose archives differ.
example : ∀ id, id ∈ fullWalk.visited ↔ id ∈ knownIds cache partWalk :=
  frontier_walk_equivalence scheme currentArchive builtArchive fuel fuel selected cache starts
    fullWalk partWalk scheme_binds full_walk part_walk (fun entry member _ => cache_built entry member)
-- The premise asks only for the entries of reached items: the entry for the abandoned transfer is
-- stale in the archive that built the cache, the whole cache was not built there, and the
-- guarantee still applies.
example : ¬ CacheBuilt scheme staleBuilt cache := stale_not_built
example : ∀ id, id ∈ fullWalk.visited ↔ id ∈ knownIds cache partWalk :=
  frontier_walk_equivalence scheme currentArchive staleBuilt fuel fuel selected cache starts
    fullWalk partWalk scheme_binds full_walk part_walk stale_reached_built
example : currentArchive ≠ builtArchive ∧ partWalk.reached.length = 1 ∧ cache.length = 3 ∧
    starts.length = 2 := by
  refine ⟨fun same => ?_, by decide, by decide, by decide⟩
  have := congrFun same (idOf 5)
  revert this; decide

-- The walk to the mints, expected from the fixture's honest chain by the oracle, never from the walk.
def sameIds (first second : List Bytes) : Bool :=
  first.all (· ∈ second) && second.all (· ∈ first)
example : sameIds fullWalk.visited (oracleIds honest starts) = true := by decide
example : sameIds (knownIds cache partWalk) (oracleIds honest starts) = true := by decide
example : oracleIds honest starts =
    [idOf 5, idOf 6, idOf 4, idOf 3, idOf 2, idOf 1] := by decide
-- Content addressing: what the cache holds was built over another chain and another provider.
example : sameIds (cachedIds cache (idOf 4, true)) (oracleIds earlier [ref 4 0]) = true := by decide
example : cache.map (·.2) =
    [[idOf 4, idOf 2, idOf 1, idOf 3, idOf 1], [idOf 7, idOf 2, idOf 1],
     [idOf 8, idOf 2, idOf 1]] := by decide
-- The fixture has a split (the mint's two outputs, the right transfer's two outputs), a merge
-- (three inputs, one not carrying), a valid and an invalid view of one id, and an unreached item.
example : mintBody.outputs.length = 2 ∧ mergeBody.inputs.length = 3 ∧
    (idOf 4, true) ∈ partWalk.reached ∧ (idOf 7, true) ∉ partWalk.reached := by decide

-- Walks: what is entered and what is reached.
example : walkToMints scheme currentArchive fuel selected starts = .ok fullWalk := full_walk
example : walkToFrontier scheme currentArchive fuel selected frontier starts = .ok partWalk :=
  part_walk
-- A reached item is not entered; a mint is entered and its inputs are not followed.
example : idOf 4 ∉ partWalk.visited := by decide
example : walkToMints scheme currentArchive fuel selected [ref 1 0] = .ok ⟨[idOf 1], []⟩ := by decide
example : walkToMints scheme (withServed currentArchive (idOf 0) none) fuel selected [ref 1 0] =
    .ok ⟨[idOf 1], []⟩ := by decide
-- The stop is the frontier's: nothing outside it stops the walk, whatever the provider serves.
example : walkToFrontier scheme currentArchive fuel selected [] starts = .ok fullWalk := by decide
example : walkToFrontier scheme currentArchive fuel selected [(idOf 1, true)] [ref 5 0] =
    .ok ⟨[idOf 5, idOf 4, idOf 2, idOf 3],
      [(idOf 1, true), (idOf 1, true)]⟩ := by decide
-- A frontier item is an id with its branch: the same id on the other branch is another item.
example : walkToFrontier scheme currentArchive fuel selected frontier [branchStart] =
    .ok ⟨[idOf 8, idOf 3, idOf 1], []⟩ := by decide
example : walkToFrontier scheme currentArchive fuel selected [(idOf 8, true)] [branchStart] =
    .ok ⟨[], [(idOf 8, true)]⟩ := by decide
example : walkToFrontier scheme builtArchive fuel selected frontier [ref 8 1] =
    .ok ⟨[], [(idOf 8, false)]⟩ := by decide
-- The collateral branch is entered through the index just after the outputs, on an invalid flag.
example : walkToMints scheme builtArchive fuel selected [ref 8 1] =
    .ok ⟨[idOf 8, idOf 2, idOf 1], []⟩ := by decide

-- Refusals, every one at the selected point and never a partial result.
private def refused : Except Refusal GraphWalk := .error (.evidenceFailure selected)
-- A fuel bound counts every link checked: ten here, five for the frontier walk.
example : walkToMints scheme currentArchive 10 selected starts = .ok fullWalk := by decide
example : walkToMints scheme currentArchive 9 selected starts = refused := by decide
example : walkToMints scheme currentArchive 0 selected starts = refused := by decide
example : walkToFrontier scheme currentArchive 5 selected frontier starts = .ok partWalk := by decide
example : walkToFrontier scheme currentArchive 4 selected frontier starts = refused := by decide
example : walkToMints scheme currentArchive 0 selected [] = .ok ⟨[], []⟩ := by decide
-- An input the provider withholds is a refusal, never a dropped input: it might carry the token.
example : walkToMints scheme (withServed currentArchive (idOf 2) none) fuel selected starts =
    refused := by decide
example : walkToMints scheme (withServed currentArchive (idOf 0) none) fuel selected starts =
    refused := by decide
-- The body hash: a forged mint served under the merge's id.
example : walkToMints scheme substitutedArchive fuel selected starts = refused := by decide
example : scheme.txHash [9] ≠ idOf 4 := by decide
-- A start must carry, and its flag must agree with the branch its index selects.
example : walkToMints scheme currentArchive fuel selected [ref 0 0] = refused := by decide
example : walkToMints scheme (withServed currentArchive (idOf 5) (some ⟨[5], false⟩)) fuel selected
    starts = refused := by decide
example : walkToMints scheme currentArchive fuel selected [ref 8 1] = refused := by decide
example : walkToMints scheme currentArchive fuel selected [ref 5 3] = refused := by decide
-- The served flag must agree with the branch of every reference, one whose output does not carry
-- the token included: the funding input of the merge, served as invalid, is refused.
example : walkToMints scheme (withServed currentArchive (idOf 0) (some ⟨[0], false⟩)) fuel selected
    starts = refused := by decide
example : walkToMints scheme (withServed currentArchive (idOf 0) (some ⟨[0], true⟩)) fuel selected
    starts = .ok fullWalk := by decide

-- Rollback: the security parameter is a variable; the fixture picks two.
example : Certain 2 mainChain (p 2) := by decide
example : ¬ Certain 2 mainChain (p 3) := by decide
example : (List.range 3).all (fun depth =>
    decide (canonical (p 2) (rollback depth fork mainChain))) = true := by decide
example : ¬ canonical (p 2) (rollback 3 fork mainChain) := by decide
example : ¬ canonical (p 3) (rollback 2 fork mainChain) := by decide
example : CertainItem 2 blockOf mainChain (idOf 4, true) := ⟨p 2, by decide, by decide⟩
example : ¬ CertainItem 2 blockOf mainChain (idOf 5, true) := by
  rintro ⟨point, found, certain⟩
  have known : blockOf (idOf 5, true) = some (p 4) := by decide
  rw [known] at found
  cases found
  revert certain; decide
example : ¬ Certain 1 shortChain (p 1) := by decide
example : Certain 0 shortChain (p 1) := by decide

-- Reconciliation: the reached entry is kept, the other two are dropped with their state.
example : reconcile cache partWalk = [mergeEntry] := by decide
example : reconcile cache claimWalk = [mergeEntry] := by decide
example : reconcile cache ⟨[], []⟩ = [] := by decide
example : (cache.filter fun entry => !decide (entry ∈ reconcile cache partWalk)).map (·.2) =
    [[idOf 7, idOf 2, idOf 1], [idOf 8, idOf 2, idOf 1]] := by decide

end Lockness.Tests.Frontier
