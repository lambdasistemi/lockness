import Lockness.Windows
import Lockness.Counterexamples.Fixtures

namespace Lockness.Counterexamples.WindowsExamples
open Lockness.Counterexamples

-- Three trusted anchors and one untrusted key.
def keyA : Key := [1]
def keyB : Key := [2]
def keyC : Key := [3]
def keyU : Key := [9]

-- Points of one chain, oldest first. The third and fourth share a slot; the first and fifth too,
-- below the newest slot.
def firstPoint : Chainpoint := ⟨[0], 10, [1]⟩
def secondPoint : Chainpoint := ⟨[0], 11, [2]⟩
def thirdPoint : Chainpoint := ⟨[0], 12, [3]⟩
def rivalPoint : Chainpoint := ⟨[0], 12, [4]⟩
def lowRivalPoint : Chainpoint := ⟨[0], 10, [5]⟩

-- Agreement needs two distinct keys, so it stays satisfied when keys are added.
def quorumPolicy : Policy :=
  { honestPolicy with
    trustedKeys := [keyA, keyB, keyC]
    agreement := fun keys => decide (∃ left ∈ keys, ∃ right ∈ keys, left ≠ right) }
def unanimousPolicy : Policy :=
  { quorumPolicy with agreement := fun keys => decide (∀ key ∈ [keyA, keyB, keyC], key ∈ keys) }
def pairPolicy : Policy :=
  { quorumPolicy with trustedKeys := [keyA, keyB] }
-- Accepts exactly the sets of two keys: a third key withdraws what two accept.
def exactlyTwoPolicy : Policy :=
  { quorumPolicy with agreement := fun keys => decide (keys.length = 2) }

def window (key : Key) (points : List Chainpoint) : AnchorWindow := ⟨key, points⟩

def agreeingWindows : List AnchorWindow :=
  [window keyA [firstPoint, secondPoint, thirdPoint], window keyB [firstPoint, secondPoint, thirdPoint],
    window keyC [firstPoint, secondPoint, thirdPoint]]
-- The third anchor has not seen the newest point yet.
def laggingWindows : List AnchorWindow :=
  [window keyA [firstPoint, secondPoint, thirdPoint], window keyB [firstPoint, secondPoint, thirdPoint],
    window keyC [firstPoint, secondPoint]]
-- The newest point is published by one anchor only.
def singleWindows : List AnchorWindow :=
  [window keyA [firstPoint, secondPoint, thirdPoint], window keyB [firstPoint, secondPoint],
    window keyC [firstPoint, secondPoint]]
def disjointWindows : List AnchorWindow :=
  [window keyA [firstPoint], window keyB [secondPoint], window keyC [thirdPoint]]
-- The second point is published by one trusted anchor and one untrusted key.
def untrustedWindows : List AnchorWindow :=
  [window keyA [firstPoint, secondPoint], window keyB [firstPoint],
    window keyU [firstPoint, secondPoint]]
-- Two distinct points share the newest slot.
def tieWindows : List AnchorWindow :=
  [window keyA [firstPoint, thirdPoint, rivalPoint], window keyB [firstPoint, thirdPoint, rivalPoint],
    window keyC [firstPoint]]
-- A tie below the newest slot and one point repeated within and across windows.
def lowTieWindows : List AnchorWindow :=
  [window keyA [firstPoint, lowRivalPoint, thirdPoint, thirdPoint],
    window keyB [firstPoint, lowRivalPoint, thirdPoint],
    window keyC [firstPoint, lowRivalPoint, thirdPoint]]
-- One key supplying two windows still supplies one key.
def duplicateWindows : List AnchorWindow :=
  [window keyA [firstPoint, secondPoint], window keyA [firstPoint, secondPoint],
    window keyB [firstPoint]]
-- A trusted anchor that supplied no window.
def missingWindows : List AnchorWindow :=
  [window keyA [firstPoint, secondPoint], window keyB [firstPoint, secondPoint]]

-- Every trusted anchor publishes the first point and nothing else.
def commonWindows : List AnchorWindow :=
  [window keyA [firstPoint], window keyB [firstPoint], window keyC [firstPoint]]

-- The view taken as the union of the windows: no agreement is consulted.
def unionView (_policy : Policy) (windows : List AnchorWindow) : List Chainpoint :=
  (windows.flatMap AnchorWindow.points).eraseDups

-- The keys of every window containing the point, trusted or not.
def endorsersOfAny (windows : List AnchorWindow) (point : Chainpoint) : List Key :=
  ((windows.filter fun window => decide (point ∈ window.points)).map AnchorWindow.key).eraseDups

-- The view that counts windows whose key is not trusted.
def untrustedView (policy : Policy) (windows : List AnchorWindow) : List Chainpoint :=
  ((windows.flatMap AnchorWindow.points).filter fun point =>
    decide (Candidate policy (endorsersOfAny windows point))).eraseDups

end Lockness.Counterexamples.WindowsExamples
