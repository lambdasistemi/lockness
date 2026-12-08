import Lockness.Counterexamples.TwoTreeFixtures

namespace Lockness.Counterexamples.TwoTreeExamples
open AppExamples LedgerExamples VerdictExamples CompletenessExamples

-- The acceptance composition with its member check as a parameter. Only the counterexamples use
-- it; Tests.TwoTree proves that with verifyMember it is acceptMember.
def acceptMemberUsing
    (check : Policy → TwoTreeScheme → Root → Chainpoint → Tree → IndexKey → MemberAnswer →
      Except Refusal MemberClaim)
    (policy : Policy) (scheme : TwoTreeScheme) (publications : List Publication)
    (selectedPoint : Chainpoint) (tree : Tree) (key : IndexKey) (answer : MemberAnswer) :
    Except Refusal MemberClaim :=
  match acceptContextRoot policy publications selectedPoint with
  | .error refusal => .error refusal
  | .ok root => check policy scheme root selectedPoint tree key answer

-- The verifier that checks the leaf against the served output bytes instead of their hash.
def verifyMemberUnhashed (policy : Policy) (scheme : TwoTreeScheme) (acceptedRoot : Root)
    (selectedPoint : Chainpoint) (tree : Tree) (key : IndexKey) (answer : MemberAnswer) :
    Except Refusal MemberClaim :=
  if answer.point = selectedPoint then
    if scheme.combine answer.addressRoot answer.assetRoot = acceptedRoot then
      match policy.decodeObject answer.output with
      | none => .error (.evidenceFailure selectedPoint)
      | some entry =>
        if policy.objectBytes entry = answer.output then
          if scheme.checkLeaf answer.witness (answer.treeRoot tree) key answer.output = true then
            .ok ⟨selectedPoint, acceptedRoot, tree, key, entry⟩
          else .error (.evidenceFailure selectedPoint)
        else .error (.evidenceFailure selectedPoint)
    else .error (.evidenceFailure selectedPoint)
  else .error (.evidenceFailure selectedPoint)

-- MemberSoundness with CombineBinding dropped from its premises and nothing else changed.
def MemberSoundnessWithoutBinding
    (operation : Policy → TwoTreeScheme → List Publication → Chainpoint → Tree → IndexKey →
      MemberAnswer → Except Refusal MemberClaim) : Prop :=
  ∀ policy scheme publications selectedPoint tree key answer claim (ledger : Ledger)
    honestRoot honestTreeRoot honestLeaf layouts,
    HonestRootCorrespondence policy publications honestRoot →
    CombinedRootHonest scheme honestRoot honestTreeRoot →
    LeafSound scheme honestTreeRoot honestLeaf →
    TreesEndAtStore policy scheme ledger layouts honestLeaf →
    OutputHashBinding scheme → ObjectEncodingFaithful policy →
    operation policy scheme publications selectedPoint tree key answer = .ok claim →
    claim.point = selectedPoint ∧ claim.ledgerRoot = honestRoot selectedPoint ∧
      claim.tree = tree ∧ claim.key = key ∧
      claim.entry ∈ ledger selectedPoint ∧ key ∈ layouts tree claim.entry

-- An answer for the asset tree under the address-only combination: the asset root is the forged
-- one, whose leaf is an output the ledger does not store; the address root alone is signed.
def oneTreeAnswer : MemberAnswer :=
  ⟨selected, acceptedRoot, forgedTreeRoot, objectBytes impostor, leafWitness⟩
def forgedClaim : MemberClaim := ⟨selected, honestRoot selected, .asset, forgedKey, impostor⟩
-- The same forged asset root offered beside the honest address root, under the honest scheme.
def substitutedAnswer : MemberAnswer :=
  ⟨selected, addressTreeRoot, forgedTreeRoot, objectBytes impostor, leafWitness⟩

-- The output whose bytes are the leaf hash of entry₁: the unhashed check mistakes it for entry₁'s
-- leaf, and its own bytes decode to an entry the ledger does not store.
def unhashedEntry : TxIn × TxOut := ([], objectBytes entry₁)
def unhashedKey : IndexKey := addressKeyOf entry₁
def unhashedAnswer : MemberAnswer :=
  ⟨selected, addressTreeRoot, assetTreeRoot, fixtureHash (objectBytes entry₁), leafWitness⟩
def unhashedClaim : MemberClaim := ⟨selected, honestRoot selected, .address, unhashedKey, unhashedEntry⟩

-- An honest address-only output asked for in the asset tree under its address key.
def swappedKey : IndexKey := addressKeyOf entry₃
def swappedClaim : MemberClaim := ⟨selected, honestRoot selected, .asset, swappedKey, entry₃⟩

-- Any operation accepting the forged asset answer under a combination that binds the address
-- root only, with every other premise held, is not sound: the entry is not in the ledger.
theorem one_tree_root_refutes_soundness
    (operation : Policy → TwoTreeScheme → List Publication → Chainpoint → Tree → IndexKey →
      MemberAnswer → Except Refusal MemberClaim)
    (accepted : operation treePolicy oneTreeScheme publications selected .asset forgedKey
      oneTreeAnswer = .ok forgedClaim) :
    ¬ MemberSoundnessWithoutBinding operation := by
  intro sound
  obtain ⟨correspondence, combined, leafSound, ends, hashBinding, faithful⟩ :=
    one_tree_premises_inhabited
  obtain ⟨_, _, _, _, member, _⟩ := sound treePolicy oneTreeScheme publications selected .asset
    forgedKey oneTreeAnswer forgedClaim storedLedger honestRoot oneTreeHonestRoot honestLeaf
    layouts correspondence combined leafSound ends hashBinding faithful accepted
  exact absurd member (by decide)

-- Any operation accepting an output whose bytes are an honest leaf hash, under the unchanged
-- premises, is not sound: the decoded entry is not in the ledger.
theorem unhashed_leaf_refutes_soundness
    (operation : Policy → TwoTreeScheme → List Publication → Chainpoint → Tree → IndexKey →
      MemberAnswer → Except Refusal MemberClaim)
    (accepted : operation treePolicy honestScheme publications selected .address unhashedKey
      unhashedAnswer = .ok unhashedClaim) :
    ¬ MemberSoundness operation := by
  intro sound
  obtain ⟨correspondence, combined, binding, leafSound, ends, hashBinding, faithful⟩ :=
    two_tree_premises_inhabited
  obtain ⟨_, _, _, _, member, _⟩ := sound treePolicy honestScheme publications selected .address
    unhashedKey unhashedAnswer unhashedClaim storedLedger honestRoot honestTreeRoot honestLeaf
    layouts correspondence combined binding leafSound ends hashBinding faithful accepted
  exact absurd member (by decide)

-- Any operation accepting an address-tree leaf as an asset-tree member, under the unchanged
-- premises, is not sound: the key is not one of the entry's asset keys.
theorem wrong_tree_root_refutes_soundness
    (operation : Policy → TwoTreeScheme → List Publication → Chainpoint → Tree → IndexKey →
      MemberAnswer → Except Refusal MemberClaim)
    (accepted : operation treePolicy honestScheme publications selected .asset swappedKey
      (honestAnswer entry₃) = .ok swappedClaim) :
    ¬ MemberSoundness operation := by
  intro sound
  obtain ⟨correspondence, combined, binding, leafSound, ends, hashBinding, faithful⟩ :=
    two_tree_premises_inhabited
  obtain ⟨_, _, _, _, _, layoutMember⟩ := sound treePolicy honestScheme publications selected
    .asset swappedKey (honestAnswer entry₃) swappedClaim storedLedger honestRoot honestTreeRoot
    honestLeaf layouts correspondence combined binding leafSound ends hashBinding faithful accepted
  have outside : swappedKey ∉ keysAt .asset entry₃ := by decide
  exact outside layoutMember

-- Any operation accepting a forged asset root offered beside the honest address root, under the
-- unchanged premises, is not sound: the pair of roots does not combine to the accepted root and
-- the accepted entry is not in the ledger.
theorem substituted_tree_root_refutes_soundness
    (operation : Policy → TwoTreeScheme → List Publication → Chainpoint → Tree → IndexKey →
      MemberAnswer → Except Refusal MemberClaim)
    (accepted : operation treePolicy honestScheme publications selected .asset forgedKey
      substitutedAnswer = .ok forgedClaim) :
    ¬ MemberSoundness operation := by
  intro sound
  obtain ⟨correspondence, combined, binding, leafSound, ends, hashBinding, faithful⟩ :=
    two_tree_premises_inhabited
  obtain ⟨_, _, _, _, member, _⟩ := sound treePolicy honestScheme publications selected .asset
    forgedKey substitutedAnswer forgedClaim storedLedger honestRoot honestTreeRoot honestLeaf
    layouts correspondence combined binding leafSound ends hashBinding faithful accepted
  exact absurd member (by decide)

end Lockness.Counterexamples.TwoTreeExamples
