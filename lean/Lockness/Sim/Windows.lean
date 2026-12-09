import Lockness.Counterexamples.WindowsFixtures

namespace Lockness.Sim
open Counterexamples.WindowsExamples

private def expectTrue (label : String) (condition : Bool) : IO Bool := do
  if condition then return true
  IO.eprintln s!"unexpected anchors outcome: {label}"
  return false

private def expectView (label : String) (actual expected : List Chainpoint) : IO Bool := do
  if decide (actual = expected) then return true
  IO.eprintln s!"unexpected anchors outcome: {label} {reprStr actual}; expected {reprStr expected}"
  return false

private def expectSelected (label : String) (actual expected : Option Chainpoint) : IO Bool := do
  if decide (actual = expected) then return true
  IO.eprintln s!"unexpected anchors outcome: {label} {reprStr actual}; expected {reprStr expected}"
  return false

private def slotOf (point : Option Chainpoint) : String :=
  match point with
  | some chosen => s!"slot {chosen.slot}"
  | none => "no point"

private def slots (points : List Chainpoint) : List Nat := points.map (·.slot)

-- Stated, not proved: what a shared point does not give.
private def limit : String :=
  "the selected point is at most as fresh as the slowest anchor of the accepted set that endorses it, an anchor outside that set may lag further, and no wall-clock freshness and no continuing canonicality follow from a shared point"

def anchorsScenario (scenario : String) : IO UInt32 := do
  match scenario with
  | "agreeing" =>
    let view := chainView quorumPolicy agreeingWindows
    unless ← expectView "three anchors on one fork, two of three agreeing" view
        [firstPoint, secondPoint, thirdPoint] do return 1
    unless ← expectSelected "the newest common point" (selectPoint quorumPolicy agreeingWindows)
        (some thirdPoint) do return 1
    unless ← expectTrue "the view lists each point once, although every window holds it"
        (decide view.Nodup) do return 1
    unless ← expectTrue "every point is endorsed by all three anchors"
        (view.all fun point => decide (endorsers quorumPolicy agreeingWindows point = [keyA, keyB, keyC])) do
      return 1
    unless ← expectTrue "the union of the windows is the view when the anchors agree"
        (decide (unionView quorumPolicy agreeingWindows = view)) do return 1
    IO.println s!"agreeing the three windows hold the slots {reprStr (slots view)} on one fork; every point has the endorsers {reprStr (endorsers quorumPolicy agreeingWindows thirdPoint)}, a set the agreement policy accepts, so the view is the whole window and the newest common point is {slotOf (selectPoint quorumPolicy agreeingWindows)}; limit: {limit}"
    return 0
  | "lagging-anchor" =>
    unless ← expectView "two of three agree on the newest point" (chainView quorumPolicy laggingWindows)
        [firstPoint, secondPoint, thirdPoint] do return 1
    unless ← expectSelected "the lagging third anchor is not needed by a quorum of two"
        (selectPoint quorumPolicy laggingWindows) (some thirdPoint) do return 1
    unless ← expectTrue "its endorsers are the two anchors that publish it"
        (decide (endorsers quorumPolicy laggingWindows thirdPoint = [keyA, keyB])) do return 1
    -- Every trusted anchor is required: the view stops where the slowest anchor stopped.
    unless ← expectView "all three required" (chainView unanimousPolicy laggingWindows)
        [firstPoint, secondPoint] do return 1
    unless ← expectSelected "the selection is as fresh as the lagging anchor"
        (selectPoint unanimousPolicy laggingWindows) (some secondPoint) do return 1
    IO.println s!"lagging-anchor the third anchor publishes only {reprStr (slots [firstPoint, secondPoint])}: a quorum of two selects {slotOf (selectPoint quorumPolicy laggingWindows)}, endorsed by {reprStr (endorsers quorumPolicy laggingWindows thirdPoint)}, while requiring all three selects {slotOf (selectPoint unanimousPolicy laggingWindows)}; limit: {limit}"
    return 0
  | "single-publisher-quorum" =>
    let view := chainView quorumPolicy singleWindows
    unless ← expectView "a point only one anchor publishes is not in the view" view
        [firstPoint, secondPoint] do return 1
    unless ← expectSelected "the newest point of the view" (selectPoint quorumPolicy singleWindows)
        (some secondPoint) do return 1
    unless ← expectTrue "the newest point has one endorser"
        (decide (endorsers quorumPolicy singleWindows thirdPoint = [keyA])) do return 1
    -- The union of the windows selects it: the agreement policy is not consulted.
    unless ← expectSelected "the union of the windows selects the single publisher's point"
        (selectFrom unionView quorumPolicy singleWindows) (some thirdPoint) do return 1
    -- Two windows of one key are one key.
    unless ← expectView "duplicate windows of one key" (chainView quorumPolicy duplicateWindows)
        [firstPoint] do return 1
    unless ← expectSelected "duplicate windows of one key select the common point"
        (selectPoint quorumPolicy duplicateWindows) (some firstPoint) do return 1
    IO.println s!"single-publisher-quorum the point at {slotOf (some thirdPoint)} is published by {reprStr (endorsers quorumPolicy singleWindows thirdPoint)} only, so a quorum of two keeps it out of the view and selects {slotOf (selectPoint quorumPolicy singleWindows)}; the union of the windows selects {slotOf (selectFrom unionView quorumPolicy singleWindows)}; two windows of one key still supply one key; limit: {limit}"
    return 0
  | "disjoint-windows" =>
    unless ← expectView "no point is published by two anchors" (chainView quorumPolicy disjointWindows) [] do
      return 1
    unless ← expectSelected "nothing is selected" (selectPoint quorumPolicy disjointWindows) none do
      return 1
    unless ← expectTrue "every window holds a point"
        (disjointWindows.all fun held => decide (held.points ≠ [])) do return 1
    unless ← expectSelected "the union of the windows selects one all the same"
        (selectFrom unionView quorumPolicy disjointWindows) (some thirdPoint) do return 1
    -- A trusted anchor that supplied no window holds nothing in common with the others.
    unless ← expectView "a trusted anchor with no window under a unanimous set"
        (chainView unanimousPolicy missingWindows) [] do return 1
    IO.println s!"disjoint-windows the windows hold {reprStr (disjointWindows.map fun held => slots held.points)} and share no point: the view is empty and nothing is selected, although the union of the windows would select {slotOf (selectFrom unionView quorumPolicy disjointWindows)}; a trusted anchor with no window leaves a unanimous view empty; limit: {limit}"
    return 0
  | "untrusted-window" =>
    unless ← expectView "a window whose key is not trusted is not counted"
        (chainView pairPolicy untrustedWindows) [firstPoint] do return 1
    unless ← expectSelected "the newest point the trusted anchors share"
        (selectPoint pairPolicy untrustedWindows) (some firstPoint) do return 1
    unless ← expectTrue "the second point has one trusted endorser"
        (decide (endorsers pairPolicy untrustedWindows secondPoint = [keyA])) do return 1
    -- Counting the untrusted window puts the point in the view.
    unless ← expectView "counting every window" (untrustedView pairPolicy untrustedWindows)
        [firstPoint, secondPoint] do return 1
    unless ← expectSelected "counting every window selects the second point"
        (selectFrom untrustedView pairPolicy untrustedWindows) (some secondPoint) do return 1
    IO.println s!"untrusted-window the point at {slotOf (some secondPoint)} is published by the trusted {reprStr (endorsers pairPolicy untrustedWindows secondPoint)} and by the untrusted {reprStr keyU}: the endorsers of every window would be {reprStr (endorsersOfAny untrustedWindows secondPoint)}, a set the policy accepts, but only the trusted keys count, so the view stops at {slotOf (selectPoint pairPolicy untrustedWindows)}; limit: {limit}"
    return 0
  | "tie" =>
    let view := chainView quorumPolicy tieWindows
    unless ← expectView "two distinct points at the newest slot are both in the view" view
        [firstPoint, thirdPoint, rivalPoint] do return 1
    unless ← expectTrue "they share a slot and differ in block hash"
        (decide (thirdPoint.slot = rivalPoint.slot ∧ thirdPoint ≠ rivalPoint)) do return 1
    unless ← expectSelected "the selection refuses the tie" (selectPoint quorumPolicy tieWindows) none do
      return 1
    -- A tie below the newest slot does not matter, and one point repeated is one point.
    unless ← expectSelected "a tie below the newest slot and a repeated newest point"
        (selectPoint quorumPolicy lowTieWindows) (some thirdPoint) do return 1
    unless ← expectView "the repeated point is in the view once" (chainView quorumPolicy lowTieWindows)
        [firstPoint, lowRivalPoint, thirdPoint] do return 1
    IO.println s!"tie the points {reprStr rivalPoint.blockHash} and {reprStr thirdPoint.blockHash} both sit at {slotOf (some thirdPoint)} in the view {reprStr (slots view)}: the selection refuses and chooses neither; a tie at slot {firstPoint.slot} below the newest slot and the newest point listed again do not change the selected {slotOf (selectPoint quorumPolicy lowTieWindows)}; limit: {limit}"
    return 0
  | _ =>
    IO.eprintln "unknown anchors scenario; choose agreeing, lagging-anchor, single-publisher-quorum, disjoint-windows, untrusted-window or tie"
    return 64

end Lockness.Sim
