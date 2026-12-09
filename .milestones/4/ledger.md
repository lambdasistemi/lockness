# Milestone 4 — V1, the seam for Singular and cardano-keri

GitHub milestone: https://github.com/lambdasistemi/lockness/milestone/4. Desk founded 2026-12-08. Snapshot of
2026-12-09 about 19:25 UTC. Binding rulings for every lane: the desk root's rulings/lane-common.md and
rulings/devnet-goal.md (operator decisions NOTE-005 to NOTE-011 of 2026-12-09, verbatim records in the desk inbox).

## Goal now (operator, 2026-12-09, outranks the original outcome test)

A working Lockness ledger provider on a devnet, in lockness-services (renamed from lockness-ledgers on 2026-12-09):
first UTxO by address with proof plus transaction lineage (transactions by ID, #10); checkpoints follow. Sessions
leave the Lockness seam (format v2 beside v1, Lean model, haskell-lockness). No new measurement machine: synthetic
mainnet-size checkpoint measurements run here; mainnet measures only an uninterrupted sync time and later one tip run.

## Original outcome test

1. Seam design page, CDDL v1 and corpus merged — MET (lockness PRs 47, 48, 51).
2. Lean statements (lineage, frontier, combined root) proved with counterexamples — MET (PRs 49, 50, 52, 53).
3. Asset index merged in cardano-utxo-csmt — MET (PR 263, 75f99e0).
4. Sizing report preprod and mainnet — PARTIAL, page at https://lambdasistemi.github.io/lockness-services/sizing/ .
   lockness-ledgers #7 (archive scan near tip) fixed: chain-follower PR 31 (ef0f45d), pin bump lockness-services PR 16
   (1e4ea68); resumed mainnet scan follows the window at 9.2 blocks/s (was 0.07). Mainnet address sync (pid 1003320)
   running uninterrupted toward its replay (about 20:40Z) as the sync-time figure. Preprod #264 rerun died 16:53Z on
   an SDU timeout under host overload (filed as cardano-utxo-csmt #268); left stopped pending the operator.
5. haskell-lockness in CI with corpus types and a Koios backend — MET (PRs 5, 6, 7, 9, 12).

## Lanes

| lane | repository and work | state at snapshot | pane |
|---|---|---|---|
| devnet-provider | lockness-services #11 (M2), then #10 | rename PR 15 (640275a) and devnet harness PR 12 (a31e219) merged; slice S2 transaction index next; S3 builds on cardano-utxo-csmt #241 | %289 |
| seam-no-sessions | lockness #58 | PR 59 (format v2, corpus, design pages) open at fd44130, CI; PR 2 Lean model in RED | %287 |
| haskell-no-sessions | haskell-lockness #13 | RED c65aeb5 under repair (review 001, three findings); code waits on PR 59 merge | %288 |
| t251-checkpoints | cardano-utxo-csmt #241, then #251 synthetic, #266 | #250 PRs 265 (4f6b848) and 267 (0364aae) merged, #250 open on criteria 1, 2, 4, 6; #241 slice 1 surface at 2fe4ac3, two findings in last repair; upstream findings to confirm and file | %265 |
| ledgers-t1-sizing | lockness-services #1 | PARKED 18:58Z, wake on mainnet sync replay, switch to following, ready, or death | %283 |
| t43-design-record, model-lean, t242-asset-index, haskell-seam | done | retired | closed |

## Decisions taken by the desk this afternoon (the operator may overrule)

- First devnet delivery is in-process (lockness-services implements haskell-lockness's provider interface); HTTP
  (lockness #14) after the minimum. #10 byte source: copy of transaction bytes in its own column, provisional.
- Seam v2 requests: state reads name a point or the tip; archive reads (transactions, lineage) and provider reads
  (tip, served-network, profile, points-held) name none; every request names its network; every ANSWER states the
  point it was read at (constitution principle 3). Points-held reports when a point stops being held.
- lockness-services milestone M2 "Provider and anchor on devnet" holds #10, #11, #13 (anchor).
- CI on the self-hosted runner: the build plan of each PR merge commit and of main is evaluated locally before
  hosted runs (runner cannot instantiate it; host defect reported to the operator).
- Repair policy unchanged: a line blocked twice gets one last repair; a third block returns to the desk when it
  could serve wrong data.

## Waiting on the operator

1. Role names in lockness's decision record (lockness-anchors / lockness-ledgers): keep as roles (desk
   recommendation) or rename.
2. #264: leave until a quiet host (recommendation), resume the dead preprod sync, or restart from genesis.
3. Host defect: the self-hosted runner cannot instantiate import-from-derivation build plans; where its
   configuration lives.
4. Older: #43's three items into #35's acceptance list; the uncommitted llm-settings changes.
