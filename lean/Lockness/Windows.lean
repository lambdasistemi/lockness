import Lockness.Root

namespace Lockness

-- The points an anchor publishes on its current fork, oldest first. Input contract, documented and
-- not enforced: each command takes one current window per key, refreshed for that command; nothing
-- is carried between commands.
structure AnchorWindow where
  key : Key
  points : List Chainpoint
  deriving DecidableEq, Repr

-- The trusted keys, without duplicates, whose windows contain the point.
def endorsers (policy : Policy) (windows : List AnchorWindow) (point : Chainpoint) : List Key :=
  let published :=
    ((windows.filter fun window => decide (point ∈ window.points)).map AnchorWindow.key).eraseDups
  published.filter fun key => decide (key ∈ policy.trustedKeys)

-- The points that some set of trusted keys accepted by the agreement policy all publish.
def chainView (policy : Policy) (windows : List AnchorWindow) : List Chainpoint :=
  let published := windows.flatMap AnchorWindow.points
  (published.filter fun point =>
    decide (Candidate policy (endorsers policy windows point))).eraseDups

-- The greatest slot of the points, zero for none.
def newestSlot : List Chainpoint → Nat
  | [] => 0
  | point :: rest => max point.slot (newestSlot rest)

-- The newest point of a view. Distinct points sharing the newest slot are refused, never chosen
-- arbitrarily; one point repeated is a single newest point.
def selectFrom (view : Policy → List AnchorWindow → List Chainpoint) (policy : Policy)
    (windows : List AnchorWindow) : Option Chainpoint :=
  let points := view policy windows
  match (points.filter fun point => decide (point.slot = newestSlot points)).eraseDups with
  | [point] => some point
  | _ => none

def selectPoint : Policy → List AnchorWindow → Option Chainpoint :=
  selectFrom chainView

-- Limit, stated and not proved: the selected point is at most as fresh as the slowest anchor of the
-- accepted set that endorses it, and an anchor outside that set may lag further. No wall-clock
-- freshness and no continuing canonicality follow from a shared point.

-- A larger set of distinct keys is accepted whenever a smaller set of distinct keys is.
def AgreementMonotone (policy : Policy) : Prop :=
  ∀ keys keys' : List Key, keys.Nodup → keys'.Nodup → keys ⊆ keys' →
    policy.agreement keys = true → policy.agreement keys' = true

-- Every key is trusted and has a window containing the point.
def PublishedBy (policy : Policy) (windows : List AnchorWindow) (point : Chainpoint)
    (keys : List Key) : Prop :=
  ∀ key ∈ keys, key ∈ policy.trustedKeys ∧
    ∃ window ∈ windows, window.key = key ∧ point ∈ window.points

-- view-sound: every point of the view is published by every key of an accepted set of trusted keys.
def ViewSound (view : Policy → List AnchorWindow → List Chainpoint) : Prop :=
  ∀ policy windows point, point ∈ view policy windows →
    ∃ keys, Candidate policy keys ∧ PublishedBy policy windows point keys

-- view-complete: under a monotone agreement every point an accepted set publishes is in the view.
def ViewComplete (view : Policy → List AnchorWindow → List Chainpoint) : Prop :=
  ∀ policy windows point keys, AgreementMonotone policy → Candidate policy keys →
    PublishedBy policy windows point keys → point ∈ view policy windows

-- The same statement without the monotonicity premise: it does not hold, see the refutation.
def ViewCompleteUnconditional (view : Policy → List AnchorWindow → List Chainpoint) : Prop :=
  ∀ policy windows point keys, Candidate policy keys →
    PublishedBy policy windows point keys → point ∈ view policy windows

-- Some point lies in the window of every trusted key; a trusted key with no window breaks it.
def CommonPrefixWithinWindows (policy : Policy) (windows : List AnchorWindow) : Prop :=
  ∃ common, ∀ key ∈ policy.trustedKeys, ∃ window ∈ windows, window.key = key ∧
    common ∈ window.points

-- Two distinct points share the greatest slot of the points.
def TieAtNewest (points : List Chainpoint) : Prop :=
  ∃ first ∈ points, ∃ second ∈ points, first ≠ second ∧ first.slot = second.slot ∧
    ∀ other ∈ points, other.slot ≤ first.slot

-- The selection of a non-empty view fails exactly on a tie at the newest slot.
def ExactSelection (view : Policy → List AnchorWindow → List Chainpoint) : Prop :=
  ∀ policy windows, view policy windows ≠ [] →
    (selectFrom view policy windows = none ↔ TieAtNewest (view policy windows))

-- view-non-empty: a point common to every trusted window and a fully accepted trusted set give a
-- non-empty view, and its selection fails only on a tie.
def ViewNonEmpty (view : Policy → List AnchorWindow → List Chainpoint) : Prop :=
  ∀ policy windows, CommonPrefixWithinWindows policy windows → AgreementMonotone policy →
    Candidate policy policy.trustedKeys.eraseDups →
    view policy windows ≠ [] ∧
      (selectFrom view policy windows = none ↔ TieAtNewest (view policy windows))

-- newest-common: the selected point is in the view and no point of the view is newer.
def NewestCommon (view : Policy → List AnchorWindow → List Chainpoint) : Prop :=
  ∀ policy windows point, selectFrom view policy windows = some point →
    point ∈ view policy windows ∧ ∀ other ∈ view policy windows, other.slot ≤ point.slot

-- The agreement policy rejects every set of fewer than two keys.
def QuorumPolicy (policy : Policy) : Prop :=
  ∀ keys : List Key, keys.length < 2 → policy.agreement keys = false

-- At most one trusted key publishes the point, however many windows that key supplied.
def OnlyOneKey (policy : Policy) (windows : List AnchorWindow) (point : Chainpoint) : Prop :=
  ∀ first ∈ windows, ∀ second ∈ windows, first.key ∈ policy.trustedKeys →
    second.key ∈ policy.trustedKeys → point ∈ first.points → point ∈ second.points →
    first.key = second.key

instance (policy : Policy) (windows : List AnchorWindow) (point : Chainpoint) (keys : List Key) :
    Decidable (PublishedBy policy windows point keys) :=
  inferInstanceAs (Decidable (∀ key ∈ keys, key ∈ policy.trustedKeys ∧
    ∃ window ∈ windows, window.key = key ∧ point ∈ window.points))

instance (points : List Chainpoint) : Decidable (TieAtNewest points) :=
  inferInstanceAs (Decidable (∃ first ∈ points, ∃ second ∈ points, first ≠ second ∧
    first.slot = second.slot ∧ ∀ other ∈ points, other.slot ≤ first.slot))

instance (policy : Policy) (windows : List AnchorWindow) (point : Chainpoint) :
    Decidable (OnlyOneKey policy windows point) :=
  inferInstanceAs (Decidable (∀ first ∈ windows, ∀ second ∈ windows,
    first.key ∈ policy.trustedKeys → second.key ∈ policy.trustedKeys → point ∈ first.points →
    point ∈ second.points → first.key = second.key))

-- A set of distinct keys that all publish a point only one trusted key publishes has fewer than
-- two keys. It reads neither the view nor the selection.
theorem only_one_key_short (policy : Policy) (windows : List AnchorWindow) (point : Chainpoint)
    (keys : List Key) (only : OnlyOneKey policy windows point)
    (published : PublishedBy policy windows point keys) (distinct : keys.Nodup) :
    keys.length < 2 := by
  match keys, distinct, published with
  | [], _, _ => simp
  | [_], _, _ => simp
  | first :: second :: rest, distinct, published =>
    exfalso
    obtain ⟨firstTrusted, firstWindow, firstMember, firstKey, firstPoint⟩ :=
      published first (by simp)
    obtain ⟨secondTrusted, secondWindow, secondMember, secondKey, secondPoint⟩ :=
      published second (by simp)
    have same := only firstWindow firstMember secondWindow secondMember
      (by rw [firstKey]; exact firstTrusted) (by rw [secondKey]; exact secondTrusted)
      firstPoint secondPoint
    exact (List.nodup_cons.mp distinct).1 (by simp [← firstKey, ← secondKey, same])

-- quorum-excludes-single: under a quorum policy a point only one trusted anchor publishes is
-- neither in the view nor selected.
def QuorumExcludesSingle (view : Policy → List AnchorWindow → List Chainpoint) : Prop :=
  ∀ policy windows point, QuorumPolicy policy → OnlyOneKey policy windows point →
    point ∉ view policy windows ∧ selectFrom view policy windows ≠ some point

end Lockness
