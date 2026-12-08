import Lockness.Counterexamples.FrontierRefutation

namespace Lockness.Sim
open Counterexamples Counterexamples.AppExamples Counterexamples.FrontierExamples

private def expectWalk (label : String) (actual expected : Except Refusal GraphWalk) : IO Bool := do
  if decide (actual = expected) then return true
  IO.eprintln s!"unexpected frontier outcome: {label} {reprStr actual}; expected {reprStr expected}"
  return false

private def expectTrue (label : String) (condition : Bool) : IO Bool := do
  if condition then return true
  IO.eprintln s!"unexpected frontier outcome: {label}"
  return false

private def refusedAt : Except Refusal GraphWalk := .error (.evidenceFailure selected)

private def sameIds (first second : List Bytes) : Bool :=
  first.all (· ∈ second) && second.all (· ∈ first)

-- The ids a result holds, or none when the walk refused.
private def idsOf (result : Except Refusal GraphWalk) : List Bytes :=
  match result with
  | .ok walk => walk.visited
  | .error _ => []

-- The expected ids come from the oracle over the fixture's chains and from the cache, never from
-- the walk under test: a walk to the mints, the known ids behind a frontier walk, the ids kept.
private def mints : Except Refusal GraphWalk :=
  walkToMints scheme currentArchive fuel selected starts
private def toFrontier : Except Refusal GraphWalk :=
  walkToFrontier scheme currentArchive fuel selected frontier starts
private def known (cacheUsed : Cache) (result : Except Refusal GraphWalk) : List Bytes :=
  match result with
  | .ok walk => knownIds cacheUsed walk
  | .error _ => []
private def kept (result : Except Refusal GraphWalk) : Cache :=
  match result with
  | .ok walk => reconcile cache walk
  | .error _ => []
private def keptIds (entries : Cache) (result : Except Refusal GraphWalk) : List Bytes :=
  idsOf result ++ entries.flatMap Prod.snd

def frontierScenario (scenario : String) : IO UInt32 := do
  let expected := oracleIds honest starts
  match scenario with
  | "frontier-equals-mints" =>
    unless ← expectWalk "walk to the mints" mints (.ok fullWalk) do return 1
    unless ← expectWalk "walk to the frontier" toFrontier (.ok partWalk) do return 1
    unless ← expectTrue "the walk to the mints holds the oracle's ids"
        (sameIds (idsOf mints) expected) do return 1
    unless ← expectTrue "the frontier walk and the cache behind its reached item hold them too"
        (sameIds (known cache toFrontier) expected) do return 1
    -- The cache was built by another provider over another chain; the walk now entered less.
    unless ← expectTrue "the walk to the frontier entered fewer links"
        (decide ((idsOf toFrontier).length < (idsOf mints).length)) do return 1
    unless ← expectTrue "the reached item is not entered"
        (decide (idOf 4 ∉ idsOf toFrontier ∧ (idOf 4, true) ∈ (match toFrontier with
          | .ok walk => walk.reached | .error _ => []))) do return 1
    -- The body hash is checked: a forged mint served under the merge's id is refused.
    unless ← expectWalk "a forged body under the merge's id"
        (walkToMints scheme substitutedArchive fuel selected starts) refusedAt do return 1
    unless ← expectWalk "a withheld input"
        (walkToMints scheme (withServed currentArchive (idOf 2) none) fuel selected starts)
        refusedAt do return 1
    unless ← expectWalk "one link short" (walkToMints scheme currentArchive 9 selected starts)
        refusedAt do return 1
    IO.println s!"frontier-equals-mints the walk to the mints lists {reprStr (idsOf mints).eraseDups}; the walk to the frontier enters {reprStr (idsOf toFrontier)} and reaches {reprStr (match toFrontier with | .ok walk => walk.reached | .error _ => [])}, and the {reprStr (cachedIds cache (idOf 4, true))} the cache holds behind it, built by another provider over another chain, complete the same set {reprStr expected}"
    return 0
  | "stop-on-claim" =>
    let claimed := walkStoppingAtClaim claimedIds scheme currentArchive fuel selected
      (claimCache.map Prod.fst) starts
    unless ← expectWalk "stop on the provider's claim" claimed (.ok claimWalk) do return 1
    unless ← expectTrue "the honest walk to the mints holds the claimed merge"
        (decide (idOf 4 ∈ idsOf mints)) do return 1
    unless ← expectTrue "the ids known after the claim hide the merge and the left transfer"
        (decide (idOf 4 ∉ known claimCache claimed ∧ idOf 2 ∉ known claimCache claimed)) do return 1
    unless ← expectTrue "the terminal's own frontier does not stop there"
        (decide ((idOf 4, true) ∉ claimCache.map Prod.fst)) do return 1
    unless ← expectWalk "the terminal's frontier walk over the same cache"
        (walkToFrontier scheme currentArchive fuel selected (claimCache.map Prod.fst) starts)
        (.ok fullWalk) do return 1
    IO.println s!"stop-on-claim the provider says the history is complete at {reprStr claimedIds}: stopping there accepts {reprStr (idsOf claimed)} and knows {reprStr (known claimCache claimed)}, hiding the merge {reprStr (idOf 4)} and the left transfer {reprStr (idOf 2)} that the walk to the mints holds; the terminal's frontier does not hold the merge, so its walk continues to {reprStr (idsOf mints).eraseDups}"
    return 0
  | "certain-after-rollback" =>
    -- k = 2 on a canonical branch of five points: positions 0 to 2 are certain, 3 and 4 are not.
    let certain := (List.range 5).filter fun i => decide (Certain 2 mainChain (p i))
    unless ← expectTrue "positions 0 to 2 are certain" (decide (certain = [0, 1, 2])) do return 1
    -- Every rollback of at most k points, to every fork, keeps every certain point canonical.
    let survive := (List.range 3).all fun depth =>
      [[], fork, [q 4]].all fun forkUsed =>
        certain.all fun i => decide (canonical (p i) (rollback depth forkUsed mainChain))
    unless ← expectTrue "every certain point survives a rollback of at most k" survive do return 1
    -- The bound is tight: a point that is not certain is removed by a rollback of k, and a
    -- certain one by a rollback of more than k.
    unless ← expectTrue "an uncertain point is removed by a rollback of k"
        (decide (¬ canonical (p 3) (rollback 2 fork mainChain))) do return 1
    unless ← expectTrue "a rollback of more than k removes a certain point"
        (decide (¬ canonical (p 2) (rollback 3 fork mainChain))) do return 1
    -- A cached item is certain when its block point is.
    unless ← expectTrue "the merge item is certain and survives"
        ((blockOf (idOf 4, true)).any (fun point => decide (Certain 2 mainChain point)) &&
          decide (canonical (p 2) (rollback 2 fork mainChain))) do return 1
    unless ← expectTrue "the live item is not certain"
        (!(blockOf (idOf 5, true)).any (fun point => decide (Certain 2 mainChain point))) do return 1
    IO.println s!"certain-after-rollback k=2 over five points: positions {reprStr certain} are certain and stay canonical after any rollback of at most 2 to any fork; position 3 is not certain and a rollback of 2 removes it; a rollback of 3 removes the certain position 2; the cached merge, verified in position 2, is certain"
    return 0
  | "probable-reached" =>
    unless ← expectWalk "walk to the frontier" toFrontier (.ok partWalk) do return 1
    let entries := kept toFrontier
    unless ← expectTrue "only the reached entry is kept" (decide (entries = [mergeEntry])) do return 1
    unless ← expectTrue "every kept entry is reached"
        (entries.all fun entry => decide (entry.1 ∈ (match toFrontier with
          | .ok walk => walk.reached | .error _ => []))) do return 1
    unless ← expectTrue "the known set after reconciliation is the walk to the mints"
        (sameIds (keptIds entries toFrontier) expected) do return 1
    IO.println s!"probable-reached the walk reaches {reprStr (match toFrontier with | .ok walk => walk.reached | .error _ => [])}: its entry is kept and with the ids walked completes {reprStr expected}"
    return 0
  | "probable-unreached" =>
    let entries := kept toFrontier
    let dropped := cache.filter fun entry => !decide (entry ∈ entries)
    unless ← expectTrue "two entries are dropped"
        (decide (dropped.map (·.1) = [(idOf 7, true), (idOf 8, false)])) do return 1
    unless ← expectTrue "their state is dropped with them"
        (decide ((entries.flatMap Prod.snd).all fun id => id ∉ [idOf 7])) do return 1
    -- The two-branch transaction is valid now: the walk enters it on its ordinary branch and the
    -- cached item, on its collateral branch, is not met; its state would put the left transfer,
    -- which the ordinary inputs never reach, in the known set.
    let branch := walkToFrontier scheme currentArchive fuel selected frontier [branchStart]
    unless ← expectWalk "the walk meets the two-branch transaction on its ordinary branch" branch
        (.ok ⟨[idOf 8, idOf 3, idOf 1], []⟩) do return 1
    unless ← expectTrue "the entry on the other branch is dropped" (decide (kept branch = [])) do
      return 1
    unless ← expectTrue "the known set is the walk to the mints"
        (sameIds (keptIds (kept branch) branch)
          (idsOf (walkToMints scheme currentArchive fuel selected [branchStart]))) do return 1
    unless ← expectTrue "the cached state of the other branch holds an id the walk never meets"
        (decide (idOf 2 ∈ cachedIds cache (idOf 8, false) ∧ idOf 2 ∉ idsOf branch)) do return 1
    IO.println s!"probable-unreached the entries {reprStr (dropped.map (·.1))} are dropped with their state {reprStr (dropped.map (·.2))}: the abandoned transfer was never reached, and the two-branch transaction is met on the ordinary branch while its cached item is the collateral one; the known set stays {reprStr (keptIds (kept branch) branch)}"
    return 0
  | "keep-unreached" =>
    -- Keeping every entry mixes the state of the rolled-back branch into the known set.
    let all := keptIds cache toFrontier
    unless ← expectTrue "the known set holds the abandoned transfer"
        (decide (idOf 7 ∈ all)) do return 1
    unless ← expectTrue "the walk to the mints never meets it" (decide (idOf 7 ∉ idsOf mints)) do
      return 1
    unless ← expectTrue "reconciling keeps it out"
        (decide (idOf 7 ∉ keptIds (kept toFrontier) toFrontier)) do return 1
    IO.println s!"keep-unreached keeping every entry puts {reprStr (idOf 7)} in the known set {reprStr all.eraseDups} although the walk to the mints holds only {reprStr (idsOf mints).eraseDups}: the state of the rolled-back branch combined with the current one; reconciliation keeps only the reached entry"
    return 0
  | _ =>
    IO.eprintln "unknown frontier scenario; choose frontier-equals-mints, stop-on-claim, certain-after-rollback, probable-reached, probable-unreached or keep-unreached"
    return 64

end Lockness.Sim
