import Lockness.Sim.AcceptRoot
import Lockness.Sim.Session
import Lockness.Sim.Ledger
import Lockness.Sim.App
import Lockness.Sim.Verdict
import Lockness.Sim.Context
import Lockness.Sim.Effect
import Lockness.Sim.Completeness
import Lockness.Sim.History
import Lockness.Sim.TwoTree
import Lockness.Sim.Lineage
import Lockness.Sim.Frontier
import Lockness.Sim.Suffix
import Lockness.Sim.Windows

def main (arguments : List String) : IO UInt32 := do
  match arguments with
  | ["accept-root", scenario] => Lockness.Sim.acceptRootScenario scenario
  | ["session", scenario] => Lockness.Sim.sessionScenario scenario
  | ["ledger", scenario] => Lockness.Sim.ledgerScenario scenario
  | ["app", scenario] => Lockness.Sim.appScenario scenario
  | ["verdict", scenario] => Lockness.Sim.verdictScenario scenario
  | ["context", scenario] => Lockness.Sim.contextScenario scenario
  | ["effect", scenario] => Lockness.Sim.effectScenario scenario
  | ["completeness", scenario] => Lockness.Sim.completenessScenario scenario
  | ["history", scenario] => Lockness.Sim.historyScenario scenario
  | ["two-tree", scenario] => Lockness.Sim.twoTreeScenario scenario
  | ["lineage", scenario] => Lockness.Sim.lineageScenario scenario
  | ["frontier", scenario] => Lockness.Sim.frontierScenario scenario
  | ["history-suffix", scenario] => Lockness.Sim.suffixScenario scenario
  | ["anchors", scenario] => Lockness.Sim.anchorsScenario scenario
  | _ =>
    IO.eprintln "usage: lockness-sim accept-root <honest|untrusted-key|subset-mutation> | session <honest|absent-point|newer-point> | ledger <honest|substituted-root|duplicate-asset> | app <honest|replaced-root|nested|ambiguous-value> | verdict <verified|no-witness|unbound-session|no-verifier|wrong-witness|misbound|promoted> | context <honest|wrong-network-point|wrong-network-publication|unaccepted-scheme|unbound-message> | effect <construct|settled-effect|rolled-back|unverified-construct|unverified-effect> | completeness <address-prefix|asset-unique|omitted-entry|extra-entry|empty-prefix|unsound-proof> | history <accepted|forged-transaction|missing-relevant|irrelevant-extras|root-comparison-removed|context-dependent-relevance|cancelling-pair> | two-tree <address-member|asset-member|substituted-tree-root|wrong-point|one-tree-root|unhashed-leaf> | lineage <complete|substituted-body|stop-on-claim|invalid-flag|two-carrying-inputs|exhausted-fuel|collateral-return|flag-disagrees|index-out-of-range> | frontier <frontier-equals-mints|stop-on-claim|certain-after-rollback|probable-reached|probable-unreached|keep-unreached> | history-suffix <accepted|not-extending|other-branch|unlinked|rollback-discard|keep-excluded> | anchors <agreeing|lagging-anchor|single-publisher-quorum|disjoint-windows|untrusted-window|tie>"
    return 64
