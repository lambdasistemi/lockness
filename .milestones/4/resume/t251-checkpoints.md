# Resume — lane t251-checkpoints (ticket owner)

Updated 2026-12-09T16:32Z.

## Identity
- Ticket owner pane %265, window `cardano-utxo-csmt-ms4-t251-checkpoints`, session lockness-v1.
  Launch: `claude --dangerously-skip-permissions --model claude-opus-5-5 --effort high`.
- Root /home/paolino/.orch-runtime/lockness/v1/t251-checkpoints. Watchdog: worker-postman (background).
  Wait: Monitor loop of wait-channels over the root (re-arm on expiry).

## Order (desk NOTE-003, operator goal: Lockness ledger provider on a devnet)
1. #250 rulings follow-up: draft PR https://github.com/lambdasistemi/cardano-utxo-csmt/pull/267
   (worktree /code/cardano-utxo-csmt-issue-250-rulings, branch docs/250-checkpoint-rulings, head 24ca97b).
   Review A02 queued to auditor-241. Then: ready, exact-head CI, merge under the existing slot
   (A-002), MERGED line says whether #250 closes. PR 265 merged 4f6b848 BEFORE NOTE-003 arrived (journaled).
2. #251 slice 1 PARKED: branch feat/251-checkpoint-baseline local-only at 0a4f8e8 (RED 7df3f36 +
   manifest 0a4f8e8); resume from commit-owner-251-s1b/handoffs/resume-251-s1b.md; review-001 block
   (auditor-251b/handoffs/verdict-001.md) to repair first. Large-state runs wait for another machine.
3. #241 slice 1 (main work): worktree /code/cardano-utxo-csmt-issue-241, branch
   feat/241-embeddable-indexer, spec commit 0810532 (local). Mandate plan/mandate-241-s1.md, gate
   plan/gate-241-s1-frozen.md (f5d32ef6). On `NOTE surface-ready sha=…` from the commit owner: push
   the branch (draft PR) and journal `NOTE surface <modules>, <revision>`.
   Slice 2 (node-clients upgrade, reuse inventory, MPFS matrix) planned after slice 1.
4. #266 after #241 is in review. Cursor bands after the devnet minimum works.

## Children
- commit-owner-241-s1: pane %284, `claude --dangerously-skip-permissions --model claude-sonnet-5-5 --effort high`,
  TMPDIR=/code/.tmp/lockness-v1/t251-checkpoints/commit-owner, START 16:31:11Z.
- auditor-241: pane %271, `codex --dangerously-bypass-approvals-and-sandbox -C /code/cardano-utxo-csmt-issue-241-audit -m gpt-6.2-sol -c model_reasoning_effort=high`,
  TMPDIR=/code/.tmp/lockness-v1/t251-checkpoints/auditor, audit worktree /code/cardano-utxo-csmt-issue-241-audit.
- Retired (in .retired-workers / .archived): commit-owner-251-s1, -251-s1b, auditor-251, -251b; 264 roots archived.

## Next action
Forward each REVIEW-REQUESTED to auditor-241 inbox; relay blocks as one-line notes; watch A02.

## NOTE-009 (#251 unparked)
After #241 slice 1 is MERGE-READY: resume #251 slice 1 with fresh seats from commit-owner-251-s1b/handoffs/resume-251-s1b.md (review-001 findings first). Synthetic mainnet-size workloads here; record load + memory pressure in receipts; databases under /srv/prod-hot/csmt-checkpoints/ removed after receipts; first figure: disk and RSS at tip with 10 snapshots after several window turns, plus 0/1/2. Then #266.
