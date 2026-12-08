import Lockness.Counterexamples.FrontierFixtures

namespace Lockness.Counterexamples.FrontierExamples
open AppExamples

-- The walk that stops where the provider says, a provider-chosen id set, instead of at an item of
-- the terminal's frontier, and nothing else changed.
def walkStoppingAtClaim (claimed : List Bytes) (scheme : LineageScheme) (archive : Archive)
    (fuel : Nat) (selectedPoint : Chainpoint) (_frontier : List FrontierItem)
    (starts : List OutRef) : Except Refusal GraphWalk :=
  walkGraph scheme archive fuel selectedPoint (fun id _ => decide (id ∈ claimed)) starts

-- The provider's claim in the counterexample: the history is complete at the merge.
def claimedIds : List Bytes := [idOf 4]
-- The terminal's cache holds only the abandoned transfer, so nothing the terminal holds is behind
-- the merge.
def claimCache : Cache := [abandonedEntry]

-- The walks over the fixture, read once by evaluation and then pinned.
def fullWalk : GraphWalk :=
  ⟨[idOf 5, idOf 4, idOf 2, idOf 1, idOf 3, idOf 1, idOf 6, idOf 3, idOf 1], []⟩
def partWalk : GraphWalk := ⟨[idOf 5, idOf 6, idOf 3, idOf 1], [(idOf 4, true)]⟩
def claimWalk : GraphWalk := partWalk

-- The premises of the guarantees are inhabited: the transaction hash binds, every cache entry was
-- built by a walk to the mints in another archive, and both walks accept.
theorem scheme_binds : TxHashBinding scheme := by
  intro first second equal
  simpa [scheme] using equal

theorem cache_built : CacheBuilt scheme builtArchive cache := by
  intro entry member
  unfold EntryBuilt
  simp only [cache, List.mem_cons, List.not_mem_nil, or_false] at member
  rcases member with rfl | rfl | rfl
  · exact ⟨ref 4 0, fuel, selected, ⟨[idOf 4, idOf 2, idOf 1, idOf 3, idOf 1], []⟩,
      by decide, by decide, by decide, by decide⟩
  · exact ⟨ref 7 0, fuel, selected, ⟨[idOf 7, idOf 2, idOf 1], []⟩,
      by decide, by decide, by decide, by decide⟩
  · exact ⟨ref 8 1, fuel, selected, ⟨[idOf 8, idOf 2, idOf 1], []⟩,
      by decide, by decide, by decide, by decide⟩

theorem claim_cache_built : CacheBuilt scheme builtArchive claimCache := by
  intro entry member
  unfold EntryBuilt
  simp only [claimCache, List.mem_cons, List.not_mem_nil, or_false] at member
  subst member
  exact ⟨ref 7 0, fuel, selected, ⟨[idOf 7, idOf 2, idOf 1], []⟩,
    by decide, by decide, by decide, by decide⟩

theorem full_walk : walkToMints scheme currentArchive fuel selected starts = .ok fullWalk := by
  decide

-- A cache entry the walk did not reach may be stale: the archive that built the cache no longer
-- holds the abandoned transfer, so the whole cache was not built there, while every entry for an
-- item the frontier walk reached was.
theorem stale_not_built : ¬ CacheBuilt scheme staleBuilt cache := by
  intro built'
  obtain ⟨ρ, -, -, -, hid, hbranch, -⟩ := built' abandonedEntry (by simp [cache])
  have same : ρ.txId = idOf 7 := hid
  simp [refBranch, checkRef, checkedBody, staleBuilt, withServed, same] at hbranch

theorem stale_reached_built : ReachedBuilt scheme staleBuilt cache partWalk := by
  intro entry member reached
  unfold EntryBuilt
  simp only [cache, List.mem_cons, List.not_mem_nil, or_false] at member
  rcases member with rfl | rfl | rfl
  · exact ⟨ref 4 0, fuel, selected, ⟨[idOf 4, idOf 2, idOf 1, idOf 3, idOf 1], []⟩,
      by decide, by decide, by decide, by decide⟩
  · exact absurd reached (by decide)
  · exact absurd reached (by decide)

-- A walk accepted under a frontier, whose known ids miss an id of the walk to the mints, refutes
-- the equivalence.
theorem hidden_refutes_equivalence {toFrontier : FrontierWalk} {now built : Archive}
    {fuel fuel' : Nat} {point : Chainpoint} {cache : Cache} {starts : List OutRef}
    {full part : GraphWalk} {id : Bytes} (built' : CacheBuilt scheme built cache)
    (fullOk : walkToMints scheme now fuel point starts = .ok full)
    (accepted : toFrontier scheme now fuel' point (cache.map Prod.fst) starts = .ok part)
    (hidden : ¬ (id ∈ full.visited ↔ id ∈ knownIds cache part)) :
    ¬ FrontierWalkEquivalence toFrontier := fun equivalence =>
  hidden (equivalence scheme now built fuel fuel' point cache starts full part scheme_binds
    fullOk accepted (fun entry member _ => built' entry member) id)

-- Stopping on the provider's claim: the walk stops at the merge although the terminal holds
-- nothing behind it, and the merge and the left transfer behind it are hidden.
theorem stop_on_claim_refutes_equivalence (toFrontier : FrontierWalk)
    (accepted : toFrontier scheme currentArchive fuel selected (claimCache.map Prod.fst) starts =
      .ok claimWalk) : ¬ FrontierWalkEquivalence toFrontier :=
  hidden_refutes_equivalence (id := idOf 4) claim_cache_built full_walk accepted (by decide)

-- The stop read from the provider: it serves every start, so the walk stops at both starts and
-- the terminal's cache holds nothing behind either.
def providerStopWalk : GraphWalk := ⟨[], [(idOf 5, true), (idOf 6, true)]⟩

theorem provider_stop_refutes_equivalence (toFrontier : FrontierWalk)
    (accepted : toFrontier scheme currentArchive fuel selected (cache.map Prod.fst) starts =
      .ok providerStopWalk) : ¬ FrontierWalkEquivalence toFrontier :=
  hidden_refutes_equivalence (id := idOf 5) cache_built full_walk accepted (by decide)

-- The unchecked body hash: the provider serves a forged mint under the merge's id. The cache
-- built from the honest merge holds the left transfer, which the forged walk to the mints never
-- meets.
def forgedFullWalk : GraphWalk :=
  ⟨[idOf 5, idOf 4, idOf 6, idOf 3, idOf 1], []⟩
def forgedPartWalk : GraphWalk := partWalk

theorem unchecked_body_hash_refutes_equivalence (toFrontier : FrontierWalk)
    (forged : walkToMints scheme substitutedArchive fuel selected starts = .ok forgedFullWalk)
    (accepted : toFrontier scheme substitutedArchive fuel selected (cache.map Prod.fst) starts =
      .ok forgedPartWalk) : ¬ FrontierWalkEquivalence toFrontier :=
  hidden_refutes_equivalence (id := idOf 2) cache_built forged accepted (by decide)

-- Keeping an entry the walk did not reach: the abandoned transfer of the rolled-back branch is
-- kept with the ids behind it, and the known ids hold an id outside the walk to the mints.
theorem keep_unreached_refutes_probable (rec : Cache → GraphWalk → Cache)
    (part : walkToFrontier scheme currentArchive fuel selected frontier starts = .ok partWalk)
    (kept : rec cache partWalk = cache) : ¬ ProbableReconciliation rec := fun probable =>
  absurd ((probable scheme currentArchive builtArchive fuel fuel selected cache starts fullWalk
    partWalk scheme_binds full_walk part (fun entry member _ => cache_built entry member)).1 abandonedEntry (by
      rw [kept]; simp [cache])) (by decide)

-- The id that would be known, absent from the walk to the mints: state from two branches.
theorem unreached_state_is_outside_the_walk :
    idOf 7 ∈ cache.flatMap Prod.snd ∧ idOf 7 ∉ fullWalk.visited := by decide

-- The weakened bound: a point of a two-point branch counts as certain although a rollback of one
-- point removes it.
theorem weakened_bound_refutes_certain (certain : Certain 1 shortChain (p 1)) :
    ¬ CertainSurvivesRollback := fun survives =>
  absurd (survives 1 1 [] shortChain (p 1) certain (by decide)) (by decide)

end Lockness.Counterexamples.FrontierExamples
