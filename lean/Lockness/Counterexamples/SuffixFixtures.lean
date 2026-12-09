import Lockness.Suffix
import Lockness.Counterexamples.HistoryFixtures

namespace Lockness.Counterexamples.SuffixExamples
open AppExamples LedgerExamples VerdictExamples CompletenessExamples HistoryExamples

-- A tree of relevant items. The shared item is the root of two branches: the selected branch
-- continues with `selectedFirst` and `selectedSecond`, the other with `otherFirst` and `otherSecond`.
def sharedItem : Reconstruction := ⟨[31, 0, 255], [([21, 0, 255], [20, 0, 255])]⟩
def selectedFirst : Reconstruction := ⟨[32, 0, 255], [([22, 0, 255], [30, 0, 255])]⟩
def selectedSecond : Reconstruction := ⟨[33, 0, 255], [([23, 0, 255], [40, 0, 255])]⟩
def otherFirst : Reconstruction := ⟨[34, 0, 255], [([24, 0, 255], [50, 0, 255])]⟩
def otherSecond : Reconstruction := ⟨[35, 0, 255], [([25, 0, 255], [60, 0, 255])]⟩

def treeRelevant (item : Reconstruction) : Bool :=
  decide (item = sharedItem ∨ item = selectedFirst ∨ item = selectedSecond ∨
    item = otherFirst ∨ item = otherSecond)

-- Each item names itself by a tag and names the id of the item before it; the shared item names none.
def treeId (item : Reconstruction) : Bytes :=
  if item = sharedItem then [1] else if item = selectedFirst then [2]
  else if item = selectedSecond then [4] else if item = otherFirst then [3]
  else if item = otherSecond then [5] else []
def treePredecessor (item : Reconstruction) : Option Bytes :=
  if item = selectedFirst ∨ item = otherFirst then some [1]
  else if item = selectedSecond then some [2] else if item = otherSecond then some [3] else none

-- The state of the first application is the id of the last item folded: it commits to the head and
-- to nothing before it. The state of the second is the number of items folded: it commits to no
-- item. Fixtures, not proposed accumulators.
def lastLinks : HashChainLinks :=
  ⟨treeId, treePredecessor, fun state => if state = [] then none else some state⟩
def countLinks : HashChainLinks := { lastLinks with headId := fun _ => none }

-- The honest state output's datum root is the root of the final state, and of no other.
def anchoredRoot (final : HistoryState) (state : HistoryState) : Root :=
  if state = final then honestAppRoot else ⟨[3], state⟩

def withSuffixFields (fold : HistoryState → Reconstruction → HistoryState) (initial final : HistoryState) :
    Policy :=
  { VerdictExamples.policy with
    relevant := treeRelevant
    fold := fold
    initial := initial
    historyRoot := anchoredRoot final }

def lastPolicy : Policy := withSuffixFields (fun _ item => treeId item) [] [4]
def countPolicy : Policy := withSuffixFields (fun state _ => [state.headD 0 + 1]) [0] [3]

-- Independent semantics: the last item's id, and a replay counting item by item.
def lastSemantics : HistorySemantics :=
  fun initial items state => state = (items.getLast?.map treeId).getD initial
def countReplay : HistoryState → List Reconstruction → HistoryState
  | state, [] => state
  | state, _ :: rest => countReplay [state.headD 0 + 1] rest
def countSemantics : HistorySemantics := fun initial items state => state = countReplay initial items

-- The honest history is the selected branch, whatever the point.
def treeHistory : AppQuery → Chainpoint → List Reconstruction :=
  fun _ _ => [sharedItem, selectedFirst, selectedSecond]

-- Kept items, oldest first. Every state is what the application's semantics reaches over the
-- history kept with it.
def lastKeptShared : KeptItem := ⟨[1], [sharedItem], [1]⟩
def lastKeptSelected : KeptItem := ⟨[2], [sharedItem, selectedFirst], [2]⟩
def lastKeptOther : KeptItem := ⟨[3], [sharedItem, otherFirst], [3]⟩
def lastKeptOtherHead : KeptItem := ⟨[5], [sharedItem, otherFirst, otherSecond], [5]⟩
def countKeptShared : KeptItem := ⟨[1], [sharedItem], [1]⟩
def countKeptOther : KeptItem := ⟨[3], [sharedItem, otherFirst], [2]⟩

-- The suffixes a provider may offer for the selected point, after the id they name.
def selectedSuffix : SuffixAnswer := ⟨[1], [selectedFirst, selectedSecond]⟩
def paddedSelectedSuffix : SuffixAnswer :=
  ⟨[1], [foreignItem, selectedFirst, foreignItem, selectedSecond, foreignItem]⟩
def otherSuffix : SuffixAnswer := ⟨[1], [otherFirst, otherSecond]⟩
def skippingSuffix : SuffixAnswer := ⟨[1], [selectedSecond]⟩
def afterOtherSuffix : SuffixAnswer := ⟨[3], [otherSecond]⟩
def afterSelectedSuffix : SuffixAnswer := ⟨[2], [selectedSecond]⟩
def misstartedSuffix : SuffixAnswer := ⟨[9], [selectedFirst, selectedSecond]⟩
def suffixOffer (answer : SuffixAnswer) : Suffixes := fun _ => some answer

-- The kept item at the honest head: nothing is left to ask for.
def lastKeptHead : KeptItem := ⟨[4], [sharedItem, selectedFirst, selectedSecond], [4]⟩

-- Expected claims come from the honest semantics: the honest ledger root, the state output's
-- datum root and the state the semantics reaches over the claimed relevant history.
def lastClaim (transactions : List Reconstruction) : HistoryClaim :=
  ⟨selected, honestRoot selected, lastPolicy.query, honestAppRoot,
    ⟨transactions, (transactions.getLast?.map treeId).getD lastPolicy.initial⟩⟩
def countClaim (transactions : List Reconstruction) : HistoryClaim :=
  ⟨selected, honestRoot selected, countPolicy.query, honestAppRoot,
    ⟨transactions, countReplay countPolicy.initial transactions⟩⟩
-- The claim of the honest relevant history at the selected point.
def honestLastClaim : HistoryClaim :=
  lastClaim ((treeHistory lastPolicy.query selected).filter lastPolicy.relevant)

-- The inclusion check of a terminal that sees the honest relevant history at the selected point:
-- a root confirms exactly the ids of that history. Its answer is read from the honest history.
def onSelectedChain (inclusion : Root) (id : Bytes) : Bool :=
  decide (inclusion = honestRoot selected) &&
    decide (id ∈ ((treeHistory lastPolicy.query selected).filter treeRelevant).map treeId)

theorem anchoredRoot_injective (final : HistoryState) (state other : HistoryState)
    (same : anchoredRoot final state = anchoredRoot final other) : state = other := by
  have scheme : honestAppRoot.scheme = [1] := by decide
  unfold anchoredRoot at same
  by_cases firstFinal : state = final <;> by_cases secondFinal : other = final <;>
    simp only [firstFinal, secondFinal, if_true, if_false] at same
  · exact firstFinal.trans secondFinal.symm
  · have := congrArg Root.scheme same
    simp [scheme] at this
  · have := congrArg Root.scheme same
    simp [scheme] at this
  · exact congrArg Root.bytes same

theorem every_tree_relevant (items : List Reconstruction)
    (relevant : ∀ item ∈ items, treeRelevant item = true) :
    ∀ item ∈ items, item = sharedItem ∨ item = selectedFirst ∨ item = selectedSecond ∨
      item = otherFirst ∨ item = otherSecond := by
  intro item member
  simpa [treeRelevant] using relevant item member


-- Folds and semantics.
theorem last_foldl (initial : HistoryState) (items : List Reconstruction) :
    items.foldl (fun _ item => treeId item) initial = (items.getLast?.map treeId).getD initial := by
  induction items generalizing initial with
  | nil => rfl
  | cons item rest ih =>
    rw [List.foldl_cons, ih]
    cases rest with
    | nil => rfl
    | cons next more =>
      obtain ⟨last, found⟩ := Option.isSome_iff_exists.mp (show ((next :: more).getLast?).isSome by simp)
      simp [List.getLast?_cons_cons, found]

theorem last_fold_deterministic : FoldDeterministic lastPolicy lastSemantics :=
  ⟨fun initial items _ => last_foldl initial items,
    fun _ _ _ _ first second => first.trans second.symm⟩

theorem countStep_foldl (initial : HistoryState) (items : List Reconstruction) :
    items.foldl (fun state _ => [state.headD 0 + 1]) initial = countReplay initial items := by
  induction items generalizing initial with
  | nil => rfl
  | cons item rest ih => exact ih _

theorem count_fold_deterministic : FoldDeterministic countPolicy countSemantics := by
  refine ⟨fun initial items _ => ?_, fun _ _ _ _ first second => first.trans second.symm⟩
  exact (countStep_foldl initial items)

theorem last_resistant : StateRootCollisionResistant lastPolicy lastSemantics :=
  fun _ _ _ _ _ _ _ _ same => anchoredRoot_injective [4] _ _ same

theorem count_resistant : StateRootCollisionResistant countPolicy countSemantics :=
  fun _ _ _ _ _ _ _ _ same => anchoredRoot_injective [3] _ _ same


-- Ids bind the items of the tree.
theorem tree_binding (policy : Policy) (links : HashChainLinks)
    (relevant : policy.relevant = treeRelevant) (ids : links.itemId = treeId) :
    ItemIdBinding policy links := by
  intro first second firstRelevant secondRelevant same
  rw [relevant] at firstRelevant secondRelevant
  rw [ids] at same
  rcases every_tree_relevant [first] (by simpa using firstRelevant) first (by simp) with
    h | h | h | h | h <;>
  rcases every_tree_relevant [second] (by simpa using secondRelevant) second (by simp) with
    h' | h' | h' | h' | h' <;>
  subst h h' <;> first | rfl | exact absurd same (by decide)

-- The honest history is a hash chain from the start.
theorem tree_honest_linked (policy : Policy) (headId : HistoryState → Option Bytes)
    (relevant : policy.relevant = treeRelevant) :
    HonestLinked policy ⟨treeId, treePredecessor, headId⟩ treeHistory := by
  intro point
  rw [relevant]
  exact rfl

-- The only asset-carrying member of the ledger is entry₁, so the honest state is final there.
theorem tree_committed (policy : Policy) (semantics : HistorySemantics) (final : HistoryState)
    (relevant : policy.relevant = treeRelevant) (root : policy.historyRoot = anchoredRoot final)
    (schemaEq : policy.schema = schema) (assetEq : policy.asset = asset)
    (reached : semantics policy.initial ((treeHistory policy.query selected).filter treeRelevant)
      final) :
    HistoryCommitted policy (ledgerFor false) carries honestDatumRoot semantics treeHistory := by
  intro point entry member carried appRoot datum
  rw [assetEq] at carried
  have same := carrying_member point entry (Or.inl member) carried
  subst same
  rw [schemaEq, honest_datum_root] at datum
  cases datum
  refine ⟨final, ?_, ?_⟩
  · simpa [treeHistory, relevant] using reached
  · rw [root]
    simp [anchoredRoot]

theorem last_committed :
    HistoryCommitted lastPolicy (ledgerFor false) carries honestDatumRoot lastSemantics treeHistory :=
  tree_committed lastPolicy lastSemantics [4] rfl rfl rfl rfl rfl

theorem count_committed :
    HistoryCommitted countPolicy (ledgerFor false) carries honestDatumRoot countSemantics
      treeHistory :=
  tree_committed countPolicy countSemantics [3] rfl rfl rfl rfl rfl

theorem last_head_committed : HeadCommitted lastPolicy lastSemantics lastLinks := by
  intro items state relevant reached
  have stateEq : state = (items.getLast?.map treeId).getD [] := reached
  cases last : items.getLast? with
  | none => simp [last] at stateEq; simp [stateEq, lastLinks]
  | some item =>
    have member := List.mem_of_getLast? last
    have known := every_tree_relevant items (fun x m => relevant x m) item member
    have nonempty : treeId item ≠ [] := by
      rcases known with h | h | h | h | h <;> subst h <;> decide
    simp [last] at stateEq
    simp [stateEq, lastLinks, nonempty]

-- Without a head, a reached state commits to no item: the third premise of the sequence guarantee.
theorem count_not_head_committed : ¬ HeadCommitted countPolicy countSemantics countLinks := by
  intro committed
  have := committed [sharedItem] [1] (by decide) rfl
  exact absurd this (by decide)

-- Every premise shared by the guarantees, for each fixture policy, on the OneShot route.
theorem last_premises :
    AcceptancePremises lastPolicy publications (ledgerFor false) honestRoot carries honestDatumRoot
      layout ∧
    FoldDeterministic lastPolicy lastSemantics ∧ StateRootCollisionResistant lastPolicy lastSemantics ∧
    HistoryCommitted lastPolicy (ledgerFor false) carries honestDatumRoot lastSemantics treeHistory ∧
    ItemIdBinding lastPolicy lastLinks ∧ HonestLinked lastPolicy lastLinks treeHistory ∧
    HeadCommitted lastPolicy lastSemantics lastLinks :=
  ⟨⟨AppExamples.fixture_correspondence false finalQuery,
      AppExamples.fixture_encoding_faithful false finalQuery,
      AppExamples.fixture_asset_sound false finalQuery,
      AppExamples.fixture_datum_sound false finalQuery,
      Or.inl ⟨AppExamples.fixture_witness_sound false finalQuery,
        AppExamples.fixture_one_shot false finalQuery⟩⟩,
    last_fold_deterministic, last_resistant, last_committed,
    tree_binding lastPolicy lastLinks rfl rfl, tree_honest_linked lastPolicy _ rfl,
    last_head_committed⟩

theorem count_premises :
    AcceptancePremises countPolicy publications (ledgerFor false) honestRoot carries honestDatumRoot
      layout ∧
    FoldDeterministic countPolicy countSemantics ∧ StateRootCollisionResistant countPolicy countSemantics ∧
    HistoryCommitted countPolicy (ledgerFor false) carries honestDatumRoot countSemantics treeHistory ∧
    ItemIdBinding countPolicy countLinks ∧ HonestLinked countPolicy countLinks treeHistory ∧
    ¬ HeadCommitted countPolicy countSemantics countLinks :=
  ⟨⟨AppExamples.fixture_correspondence false finalQuery,
      AppExamples.fixture_encoding_faithful false finalQuery,
      AppExamples.fixture_asset_sound false finalQuery,
      AppExamples.fixture_datum_sound false finalQuery,
      Or.inl ⟨AppExamples.fixture_witness_sound false finalQuery,
        AppExamples.fixture_one_shot false finalQuery⟩⟩,
    count_fold_deterministic, count_resistant, count_committed,
    tree_binding countPolicy countLinks rfl rfl, tree_honest_linked countPolicy _ rfl,
    count_not_head_committed⟩

-- The kept items are reached over relevant histories and linked from the start.
theorem last_kept_reached_linked :
    (∀ kept ∈ [lastKeptShared, lastKeptSelected, lastKeptOther, lastKeptHead, lastKeptOtherHead],
      KeptReached lastPolicy lastSemantics kept ∧ KeptLinked lastLinks kept) := by
  intro kept member
  simp only [List.mem_cons, List.not_mem_nil, or_false] at member
  rcases member with rfl | rfl | rfl | rfl | rfl <;> exact ⟨⟨by decide, rfl⟩, by decide, by decide⟩

theorem count_kept_reached_linked :
    (∀ kept ∈ [countKeptShared, countKeptOther],
      KeptReached countPolicy countSemantics kept ∧ KeptLinked countLinks kept) := by
  intro kept member
  simp only [List.mem_cons, List.not_mem_nil, or_false] at member
  rcases member with rfl | rfl <;> exact ⟨⟨by decide, rfl⟩, by decide, by decide⟩

-- The inclusion check is sound at the honest root: a confirmed id belongs to an honest item.
theorem on_chain_sound (policy : Policy) (links : HashChainLinks)
    (relevant : policy.relevant = treeRelevant) (ids : links.itemId = treeId) :
    InclusionSound policy links onSelectedChain honestRoot treeHistory selected := by
  intro id confirmed
  simp only [onSelectedChain, Bool.and_eq_true, decide_eq_true_eq] at confirmed
  obtain ⟨_, member⟩ := confirmed
  obtain ⟨item, itemMember, itemId⟩ := List.mem_map.mp member
  exact ⟨item, by simpa [treeHistory, relevant] using itemMember, by rw [ids]; exact itemId⟩

end Lockness.Counterexamples.SuffixExamples
