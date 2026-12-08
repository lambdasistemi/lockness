import Lockness.TwoTreeProofs
import Lockness.Counterexamples.TwoTreeRefutation

namespace Lockness.Tests.TwoTree
open Counterexamples Counterexamples.AppExamples Counterexamples.LedgerExamples
open Counterexamples.VerdictExamples Counterexamples.CompletenessExamples
open Counterexamples.TwoTreeExamples

-- Released declarations and signatures.
example : Tree → Tree → Bool := fun first second => decide (first = second)
example (combine : Root → Root → Root) (outputHash : Bytes → Bytes)
    (checkLeaf : Witness → Root → IndexKey → Bytes → Bool) : TwoTreeScheme :=
  ⟨combine, outputHash, checkLeaf⟩
example (scheme : TwoTreeScheme) : (Root → Root → Root) × (Bytes → Bytes) ×
    (Witness → Root → IndexKey → Bytes → Bool) := (scheme.combine, scheme.outputHash, scheme.checkLeaf)
example (point : Chainpoint) (addressRoot assetRoot : Root) (output : Bytes) (witness : Witness) :
    MemberAnswer := ⟨point, addressRoot, assetRoot, output, witness⟩
example (answer : MemberAnswer) : Chainpoint × Root × Root × Bytes × Witness :=
  (answer.point, answer.addressRoot, answer.assetRoot, answer.output, answer.witness)
example (point : Chainpoint) (ledgerRoot : Root) (tree : Tree) (key : IndexKey)
    (entry : TxIn × TxOut) : MemberClaim := ⟨point, ledgerRoot, tree, key, entry⟩
example : Policy → TwoTreeScheme → Root → Chainpoint → Tree → IndexKey → MemberAnswer →
    Except Refusal MemberClaim := verifyMember
example : Policy → TwoTreeScheme → List Publication → Chainpoint → Tree → IndexKey → MemberAnswer →
    Except Refusal MemberClaim := acceptMember

-- Ruled definitions, ascribed in full so that any change to one fails here.
example (scheme : TwoTreeScheme) (honestRoot : Chainpoint → Root)
    (honestTreeRoot : Chainpoint → Tree → Root) :
    CombinedRootHonest scheme honestRoot honestTreeRoot ↔
      ∀ p, honestRoot p = scheme.combine (honestTreeRoot p .address) (honestTreeRoot p .asset) :=
  Iff.rfl
example (scheme : TwoTreeScheme) :
    CombineBinding scheme ↔
      ∀ a b a' b', scheme.combine a b = scheme.combine a' b' → a = a' ∧ b = b' := Iff.rfl
example (scheme : TwoTreeScheme) (honestTreeRoot : Chainpoint → Tree → Root)
    (honestLeaf : Chainpoint → Tree → IndexKey → Bytes → Prop) :
    LeafSound scheme honestTreeRoot honestLeaf ↔
      ∀ p tree w key value, scheme.checkLeaf w (honestTreeRoot p tree) key value = true →
        honestLeaf p tree key value := Iff.rfl
example (policy : Policy) (scheme : TwoTreeScheme) (ledger : Ledger) (layouts : Tree → KeyLayout)
    (honestLeaf : Chainpoint → Tree → IndexKey → Bytes → Prop) :
    TreesEndAtStore policy scheme ledger layouts honestLeaf ↔
      ∀ p tree key value, honestLeaf p tree key value →
        ∃ entry ∈ ledger p, key ∈ layouts tree entry ∧
          value = scheme.outputHash (policy.objectBytes entry) := Iff.rfl
example (scheme : TwoTreeScheme) : OutputHashBinding scheme ↔ Function.Injective scheme.outputHash :=
  Iff.rfl
example (operation : Policy → TwoTreeScheme → List Publication → Chainpoint → Tree → IndexKey →
      MemberAnswer → Except Refusal MemberClaim) :
    MemberSoundness operation ↔
      ∀ policy scheme publications selectedPoint tree key answer claim (ledger : Ledger)
        honestRoot honestTreeRoot honestLeaf layouts,
        HonestRootCorrespondence policy publications honestRoot →
        CombinedRootHonest scheme honestRoot honestTreeRoot → CombineBinding scheme →
        LeafSound scheme honestTreeRoot honestLeaf →
        TreesEndAtStore policy scheme ledger layouts honestLeaf →
        OutputHashBinding scheme → ObjectEncodingFaithful policy →
        operation policy scheme publications selectedPoint tree key answer = .ok claim →
        claim.point = selectedPoint ∧ claim.ledgerRoot = honestRoot selectedPoint ∧
          claim.tree = tree ∧ claim.key = key ∧
          claim.entry ∈ ledger selectedPoint ∧ key ∈ layouts tree claim.entry := Iff.rfl

-- The theorem names its frozen statement.
example : MemberSoundness acceptMember := accept_member_sound

-- acceptMember is the composition with verifyMember, and verifyMember is the one verifier.
example : acceptMemberUsing verifyMember = acceptMember := rfl

-- The fixture holds more than one stored output in each tree.
example : 1 < storedEntries.length := by decide
example : 1 < (storedEntries.filter fun entry => decide (keysAt .asset entry ≠ [])).length := by
  decide
example : (storedEntries.filter fun entry => decide (keysAt .asset entry = [])).length ≥ 1 := by
  decide

-- Every key of every stored output is accepted in its tree, with the claim the ledger gives,
-- read from the honest entry and layout, never from the verifier.
theorem address_members_accepted : ∀ entry ∈ storedEntries, ∀ key ∈ keysAt .address entry,
    acceptMember treePolicy honestScheme publications selected .address key (honestAnswer entry) =
      .ok ⟨selected, honestRoot selected, .address, key, entry⟩ := by decide
theorem asset_members_accepted : ∀ entry ∈ storedEntries, ∀ key ∈ keysAt .asset entry,
    acceptMember treePolicy honestScheme publications selected .asset key (honestAnswer entry) =
      .ok ⟨selected, honestRoot selected, .asset, key, entry⟩ := by decide
theorem honest_claims_read_from_ledger : ∀ entry ∈ storedEntries, ∀ key ∈ keysAt .address entry,
    honestClaim .address key = some ⟨selected, honestRoot selected, .address, key, entry⟩ := by
  decide
theorem honest_asset_claims_read_from_ledger : ∀ entry ∈ storedEntries,
    ∀ key ∈ keysAt .asset entry,
    honestClaim .asset key = some ⟨selected, honestRoot selected, .asset, key, entry⟩ := by decide

-- The premises hold together on that fixture, and the theorem then gives its conclusion for an
-- accepted member of each tree: the guarantee is not vacuous.
theorem accepted_member_is_stored (tree : Tree) (entry : TxIn × TxOut)
    (inStore : entry ∈ storedEntries) (key : IndexKey) (inTree : key ∈ keysAt tree entry) :
    ∃ claim, acceptMember treePolicy honestScheme publications selected tree key
        (honestAnswer entry) = .ok claim ∧
      claim.entry ∈ storedLedger selected ∧ key ∈ layouts tree claim.entry := by
  have accepted : acceptMember treePolicy honestScheme publications selected tree key
      (honestAnswer entry) = .ok ⟨selected, honestRoot selected, tree, key, entry⟩ := by
    cases tree
    · exact address_members_accepted entry inStore key inTree
    · exact asset_members_accepted entry inStore key inTree
  obtain ⟨correspondence, combined, binding, leafSound, ends, hashBinding, faithful⟩ :=
    two_tree_premises_inhabited
  have conclusion := accept_member_sound treePolicy honestScheme publications selected tree key
    (honestAnswer entry) ⟨selected, honestRoot selected, tree, key, entry⟩ storedLedger honestRoot
    honestTreeRoot honestLeaf layouts correspondence combined binding leafSound ends hashBinding
    faithful accepted
  exact ⟨_, accepted, conclusion.2.2.2.2⟩

-- Refusals, each at the selected point, each from one failed check.
private def refused : Except Refusal MemberClaim := .error (.evidenceFailure selected)

example : acceptMember treePolicy honestScheme publications selected .address
    (addressKeyOf entry₃) { honestAnswer entry₃ with point := otherPoint } = refused := by decide
example : acceptMember treePolicy honestScheme publications selected .asset
    forgedKey substitutedAnswer = refused := by decide
example : acceptMember treePolicy honestScheme publications selected .address
    (addressKeyOf entry₃) { honestAnswer entry₃ with assetRoot := forgedTreeRoot } = refused := by
  decide
example : acceptMember treePolicy honestScheme publications selected .address
    (addressKeyOf entry₃) { honestAnswer entry₃ with output := [1] } = refused := by decide
example : acceptMember treePolicy honestScheme publications selected .address
    (addressKeyOf entry₃) { honestAnswer entry₃ with witness := [99] } = refused := by decide
-- A key of the other tree, and a key under which the output is not stored.
example : acceptMember treePolicy honestScheme publications selected .asset
    (addressKeyOf entry₃) (honestAnswer entry₃) = refused := by decide
example : acceptMember treePolicy honestScheme publications selected .address
    (addressKeyOf entry₃) (honestAnswer entry₄) = refused := by decide
-- A decoder that names the wrong entry for an output whose leaf checks: the leaf is the honest
-- leaf of entry₃, so only the round trip refuses it. The same decoder accepts entry₁, whose own
-- bytes it decodes back to, so the refusal is the round trip and not the decoder.
private def skewedPolicy : Policy :=
  { treePolicy with decodeObject := fun bytes => (unpack bytes).map fun _ => entry₁ }
example : honestScheme.checkLeaf leafWitness addressTreeRoot (addressKeyOf entry₃)
    (fixtureHash (objectBytes entry₃)) = true := by decide
example : acceptMember skewedPolicy honestScheme publications selected .address
    (addressKeyOf entry₃) (honestAnswer entry₃) = refused := by decide
example : acceptMember skewedPolicy honestScheme publications selected .address
    (addressKeyOf entry₁) (honestAnswer entry₁) = .ok ⟨selected, honestRoot selected, .address,
      addressKeyOf entry₁, entry₁⟩ := by decide
-- The same refusals hold for the one verifier on its own.
example : verifyMember treePolicy honestScheme acceptedRoot selected .address
    (addressKeyOf entry₃) { honestAnswer entry₃ with point := otherPoint } = refused := by decide

-- Root acceptance in context keeps precedence over the answer checks.
example : acceptMember treePolicy honestScheme [] selected .address (addressKeyOf entry₃)
    (honestAnswer entry₃) = .error (.noRoot selected) := by decide
example : acceptMember { treePolicy with context := ⟨[1], [[0]]⟩ } honestScheme publications
    selected .address (addressKeyOf entry₃) (honestAnswer entry₃) = refused := by decide
example : acceptMember { treePolicy with context := ⟨[0], [[1]]⟩ } honestScheme publications
    selected .address (addressKeyOf entry₃) (honestAnswer entry₃) = refused := by decide
example : acceptMember treePolicy honestScheme [] selected .address (addressKeyOf entry₃)
    { honestAnswer entry₃ with point := otherPoint } = .error (.noRoot selected) := by decide

-- The one-tree combination and the unhashed verifier accept their forgeries; the honest scheme and
-- verifier refuse them.
example : acceptMember treePolicy oneTreeScheme publications selected .asset forgedKey oneTreeAnswer =
    .ok forgedClaim := by decide
example : acceptMember treePolicy honestScheme publications selected .asset forgedKey oneTreeAnswer =
    refused := by decide
example : forgedClaim.entry ∉ storedLedger selected := by decide
example : acceptMemberUsing verifyMemberUnhashed treePolicy honestScheme publications selected
    .address unhashedKey unhashedAnswer = .ok unhashedClaim := by decide
example : acceptMember treePolicy honestScheme publications selected .address unhashedKey
    unhashedAnswer = refused := by decide
example : unhashedClaim.entry ∉ storedLedger selected := by decide
example : ¬ CombineBinding oneTreeScheme := one_tree_not_binding

end Lockness.Tests.TwoTree
