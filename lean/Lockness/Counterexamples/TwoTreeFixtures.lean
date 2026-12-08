import Lockness.TwoTree
import Lockness.Counterexamples.CompletenessFixtures

namespace Lockness.Counterexamples.TwoTreeExamples
open AppExamples LedgerExamples VerdictExamples CompletenessExamples

-- The honest stored ledger at every point: four outputs, two of them carrying the asset. It is the
-- ground truth of every expected outcome; no expectation is read from verifyMember.
def storedEntries : List (TxIn × TxOut) := ledgerList true
def storedLedger : Ledger := ledgerOf true
def treePolicy : Policy := VerdictExamples.policy

-- Fixture keys, not proposed encodings: one address key per output, one asset key per asset held.
def addressKeyOf (entry : TxIn × TxOut) : IndexKey := [0] ++ addressOf entry.2 ++ entry.1
def assetKeysOf (entry : TxIn × TxOut) : List IndexKey :=
  (outputAsset entry.2).toList.map fun held => [1] ++ held ++ entry.1
def keysAt : Tree → (TxIn × TxOut) → List IndexKey
  | .address, entry => [addressKeyOf entry]
  | .asset, entry => assetKeysOf entry
def layouts (tree : Tree) : KeyLayout := fun entry => {key | key ∈ keysAt tree entry}

-- The leaf value is the hash of the stored output's bytes; the hash here prefixes one byte.
def fixtureHash (bytes : Bytes) : Bytes := 255 :: bytes
def leafWitness : Witness := [4, 0, 255]

-- The honest leaves of each tree: every key of every stored output and the hash of its bytes.
def leaves : Tree → List (IndexKey × Bytes)
  | .address => storedEntries.map fun entry => (addressKeyOf entry, fixtureHash (objectBytes entry))
  | .asset => storedEntries.flatMap fun entry =>
      (assetKeysOf entry).map fun key => (key, fixtureHash (objectBytes entry))

-- The honest ledger's tree roots, and a root of a tree no anchor signs.
def addressTreeRoot : Root := ⟨[3], [1, 0, 255]⟩
def assetTreeRoot : Root := ⟨[3], [2, 0, 255]⟩
def forgedTreeRoot : Root := ⟨[3], [9, 0, 255]⟩
-- A leaf that checks under the forged root: an output the ledger does not store.
def forgedKey : IndexKey := [1, 99]
def forgedLeaf : IndexKey × Bytes := (forgedKey, fixtureHash (objectBytes impostor))

-- A leaf checker: honest leaves under the two honest roots, and under any other root whatever the
-- tree there happens to prove, here the forged leaf under the forged root. LeafSound constrains
-- only honest roots, so the extra clause is a legitimate scheme.
def checkLeafFor (addressRoot assetRoot : Root) (w : Witness) (root : Root) (key : IndexKey)
    (value : Bytes) : Bool :=
  decide (w = leafWitness) &&
    ((decide (root = addressRoot) && decide ((key, value) ∈ leaves .address)) ||
     (decide (root = assetRoot) && decide ((key, value) ∈ leaves .asset)) ||
     (decide (root = forgedTreeRoot) && decide ((key, value) = forgedLeaf)))

-- The honest combination signs the pair of honest roots as the accepted root; every other pair is
-- framed injectively under a scheme byte that the accepted root does not carry.
def honestCombine (first second : Root) : Root :=
  if first = addressTreeRoot ∧ second = assetTreeRoot then acceptedRoot
  else ⟨[255], pack first.scheme (pack first.bytes (pack second.scheme second.bytes))⟩

def honestScheme : TwoTreeScheme :=
  ⟨honestCombine, fixtureHash, checkLeafFor addressTreeRoot assetTreeRoot⟩

-- A combination that binds only the address root: the asset root is dropped.
def addressOnlyCombine (first _second : Root) : Root := first

-- The address tree here is the accepted root itself, which is what the dropped asset root leaves.
def oneTreeScheme : TwoTreeScheme :=
  ⟨addressOnlyCombine, fixtureHash, checkLeafFor acceptedRoot assetTreeRoot⟩

def honestTreeRoot : Chainpoint → Tree → Root := fun _ tree =>
  match tree with
  | .address => addressTreeRoot
  | .asset => assetTreeRoot
def oneTreeHonestRoot : Chainpoint → Tree → Root := fun _ tree =>
  match tree with
  | .address => acceptedRoot
  | .asset => assetTreeRoot

-- A leaf is honest exactly when a stored output has that key in that tree and that hash.
def honestLeaf : Chainpoint → Tree → IndexKey → Bytes → Prop := fun p tree key value =>
  ∃ entry ∈ storedLedger p, key ∈ layouts tree entry ∧ value = fixtureHash (objectBytes entry)

-- The honest entry stored under a key of a tree, read from the ledger and the layout only.
def honestEntryAt (tree : Tree) (key : IndexKey) : Option (TxIn × TxOut) :=
  storedEntries.find? fun entry => decide (key ∈ keysAt tree entry)

-- The claim an honest acceptance gives for a request: the selected point, the honest root, the
-- request, and the stored entry.
def honestClaim (tree : Tree) (key : IndexKey) : Option MemberClaim :=
  (honestEntryAt tree key).map fun entry => ⟨selected, honestRoot selected, tree, key, entry⟩

-- What an honest provider serves for a stored output.
def honestAnswer (entry : TxIn × TxOut) : MemberAnswer :=
  ⟨selected, addressTreeRoot, assetTreeRoot, objectBytes entry, leafWitness⟩

-- The framing separates its two arguments.
theorem pack_separates {x y x' y' : Bytes} (same : pack x y = pack x' y') : x = x' ∧ y = y' := by
  have decoded := congrArg unpack same
  rw [unpack_pack, unpack_pack] at decoded
  simp only [Option.some.injEq, Prod.mk.injEq] at decoded
  exact decoded

theorem tree_roots_distinct :
    addressTreeRoot ≠ assetTreeRoot ∧ addressTreeRoot ≠ forgedTreeRoot ∧
    assetTreeRoot ≠ forgedTreeRoot ∧ acceptedRoot ≠ assetTreeRoot ∧
    acceptedRoot ≠ forgedTreeRoot ∧ acceptedRoot ≠ addressTreeRoot := by decide

theorem accepted_root_value : acceptedRoot = ⟨[0], [0, 255, 0]⟩ := by decide

theorem honest_combine_binding : CombineBinding honestScheme := by
  intro a b a' b' same
  simp only [honestScheme, honestCombine] at same
  split at same <;> split at same
  · rename_i first second
    exact ⟨first.1.trans second.1.symm, first.2.trans second.2.symm⟩
  · have schemes := congrArg Root.scheme same
    rw [accepted_root_value] at schemes
    simp at schemes
  · have schemes := congrArg Root.scheme same
    rw [accepted_root_value] at schemes
    simp at schemes
  · have bytes := congrArg Root.bytes same
    obtain ⟨s1, rest⟩ := pack_separates bytes
    obtain ⟨s2, rest⟩ := pack_separates rest
    obtain ⟨s3, s4⟩ := pack_separates rest
    cases a; cases a'; cases b; cases b'
    simp only at s1 s2 s3 s4
    subst s1 s2 s3 s4
    exact ⟨rfl, rfl⟩

theorem fixture_hash_binding : Function.Injective fixtureHash := by
  intro first second same
  exact (List.cons.inj same).2

theorem honest_combine_honest :
    CombinedRootHonest honestScheme honestRoot honestTreeRoot := by
  intro p
  simp [honestScheme, honestCombine, honestTreeRoot, honestRoot]

theorem one_tree_combine_honest :
    CombinedRootHonest oneTreeScheme honestRoot oneTreeHonestRoot := by
  intro p
  simp [oneTreeScheme, addressOnlyCombine, oneTreeHonestRoot, honestRoot]

-- A checked honest-root leaf is a stored output's leaf, whatever the pair of honest roots.
theorem check_leaf_honest (addressRoot assetRoot : Root) (distinct : addressRoot ≠ assetRoot)
    (addressForged : addressRoot ≠ forgedTreeRoot) (assetForged : assetRoot ≠ forgedTreeRoot)
    (tree : Tree) (w : Witness) (key : IndexKey) (value : Bytes)
    (checked : checkLeafFor addressRoot assetRoot w
      (match tree with | .address => addressRoot | .asset => assetRoot) key value = true) :
    ∃ entry ∈ storedEntries, key ∈ keysAt tree entry ∧ value = fixtureHash (objectBytes entry) := by
  simp only [checkLeafFor, Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq] at checked
  cases tree
  · obtain ⟨_, (⟨_, member⟩ | ⟨rootEq, _⟩) | ⟨rootEq, _⟩⟩ := checked
    · simp only [leaves, List.mem_map, Prod.mk.injEq] at member
      obtain ⟨entry, inLedger, keyEq, valueEq⟩ := member
      exact ⟨entry, inLedger, by simp [keysAt, keyEq], valueEq.symm⟩
    · exact absurd rootEq distinct
    · exact absurd rootEq addressForged
  · obtain ⟨_, (⟨rootEq, _⟩ | ⟨_, member⟩) | ⟨rootEq, _⟩⟩ := checked
    · exact absurd rootEq.symm distinct
    · simp only [leaves, List.mem_flatMap, List.mem_map, Prod.mk.injEq] at member
      obtain ⟨entry, inLedger, other, otherMember, keyEq, valueEq⟩ := member
      exact ⟨entry, inLedger, by simpa [keysAt, keyEq] using otherMember, valueEq.symm⟩
    · exact absurd rootEq assetForged

theorem honest_leaf_sound : LeafSound honestScheme honestTreeRoot honestLeaf := by
  intro p tree w key value checked
  obtain ⟨entry, inLedger, keyIn, valueEq⟩ :=
    check_leaf_honest addressTreeRoot assetTreeRoot (by decide) (by decide) (by decide) tree w key
      value (by cases tree <;> exact checked)
  exact ⟨entry, by simpa [storedLedger, storedEntries, ledgerOf] using inLedger, keyIn, valueEq⟩

theorem one_tree_leaf_sound : LeafSound oneTreeScheme oneTreeHonestRoot honestLeaf := by
  intro p tree w key value checked
  obtain ⟨entry, inLedger, keyIn, valueEq⟩ :=
    check_leaf_honest acceptedRoot assetTreeRoot (by decide) (by decide) (by decide) tree w key
      value (by cases tree <;> exact checked)
  exact ⟨entry, by simpa [storedLedger, storedEntries, ledgerOf] using inLedger, keyIn, valueEq⟩

theorem honest_trees_end_at_store (scheme : TwoTreeScheme) (same : scheme.outputHash = fixtureHash) :
    TreesEndAtStore treePolicy scheme storedLedger layouts honestLeaf := by
  intro p tree key value honest
  obtain ⟨entry, inLedger, keyIn, valueEq⟩ := honest
  exact ⟨entry, inLedger, keyIn, by simpa [same, treePolicy, VerdictExamples.policy, appPolicy,
    policyFor] using valueEq⟩

-- Every premise of MemberSoundness, inhabited together on the honest fixture.
theorem two_tree_premises_inhabited :
    HonestRootCorrespondence treePolicy publications honestRoot ∧
    CombinedRootHonest honestScheme honestRoot honestTreeRoot ∧ CombineBinding honestScheme ∧
    LeafSound honestScheme honestTreeRoot honestLeaf ∧
    TreesEndAtStore treePolicy honestScheme storedLedger layouts honestLeaf ∧
    OutputHashBinding honestScheme ∧ ObjectEncodingFaithful treePolicy :=
  ⟨fixture_correspondence false finalQuery, honest_combine_honest, honest_combine_binding,
    honest_leaf_sound, honest_trees_end_at_store honestScheme rfl, fixture_hash_binding,
    fixture_encoding_faithful false finalQuery⟩

-- The same fixture with the combination replaced by one that binds the address root only: every
-- premise holds except CombineBinding, which fails.
theorem one_tree_premises_inhabited :
    HonestRootCorrespondence treePolicy publications honestRoot ∧
    CombinedRootHonest oneTreeScheme honestRoot oneTreeHonestRoot ∧
    LeafSound oneTreeScheme oneTreeHonestRoot honestLeaf ∧
    TreesEndAtStore treePolicy oneTreeScheme storedLedger layouts honestLeaf ∧
    OutputHashBinding oneTreeScheme ∧ ObjectEncodingFaithful treePolicy :=
  ⟨fixture_correspondence false finalQuery, one_tree_combine_honest, one_tree_leaf_sound,
    honest_trees_end_at_store oneTreeScheme rfl, fixture_hash_binding,
    fixture_encoding_faithful false finalQuery⟩

theorem one_tree_not_binding : ¬ CombineBinding oneTreeScheme := by
  intro binding
  have same := binding addressTreeRoot assetTreeRoot addressTreeRoot forgedTreeRoot rfl
  exact absurd same.2 (by decide)

end Lockness.Counterexamples.TwoTreeExamples
