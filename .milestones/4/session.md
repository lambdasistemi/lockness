# tmux session lockness-v1 — how to rebuild it

One session, one window per seat. Every ticket owner builds its own commit-owner and auditor panes inside its
window. Lane runtime roots live under /home/paolino/.orch-runtime/lockness/v1 (desk root). To resume a lane,
relaunch its owner with the same command in the same window name and paste the pointer to its brief and its
resume.md; it continues from its worktree and journal.

## window 1: lockness-ms4-v1-seam — the desk (milestone owner)
# skill: milestone-orchestrator (after orchestrator-contract), cwd /code/lockness
#   claude --dangerously-skip-permissions --model claude-opus-5-5 --effort high
# paste: Read /home/paolino/.orch-runtime/lockness/v1/brief.md and .milestones/4/resume/ms.md on the lockness milestones branch, and resume the desk.

## window lockness-ms4-t43-design-record — design record of the seam (lockness #43, CDDL child of #12)
#   cd /code/lockness && env TMPDIR=/code/.tmp/lockness-v1/t43-design-record/ticket-owner claude --dangerously-skip-permissions --model claude-opus-5-5 --effort high
# paste: Read /home/paolino/.orch-runtime/lockness/v1/t43-design-record/brief.md and its resume.md; continue.

## window lockness-ms4-t-model-lean — Lean model (lockness #41 and the issue under #16)
#   cd /code/lockness && env TMPDIR=/code/.tmp/lockness-v1/model-lean/ticket-owner claude --dangerously-skip-permissions --model claude-opus-5-5 --effort high
# paste: Read /home/paolino/.orch-runtime/lockness/v1/model-lean/brief.md and its resume.md; continue.

## window cardano-utxo-csmt-ms4-t242-asset-index — asset index (cardano-utxo-csmt #242)
#   cd /code/cardano-utxo-csmt && env TMPDIR=/code/.tmp/lockness-v1/t242-asset-index/ticket-owner claude --dangerously-skip-permissions --model claude-opus-5-5 --effort high
# paste: Read /home/paolino/.orch-runtime/lockness/v1/t242-asset-index/brief.md and its resume.md; continue.

## window lockness-ledgers-ms4-t1-sizing — sizing report (lockness-ledgers #1); long-running syncs recorded in its resume.md
#   cd /code/lockness-ledgers && env TMPDIR=/code/.tmp/lockness-v1/ledgers-t1-sizing/ticket-owner claude --dangerously-skip-permissions --model claude-opus-5-5 --effort high
# paste: Read /home/paolino/.orch-runtime/lockness/v1/ledgers-t1-sizing/brief.md and its resume.md; continue.

## window haskell-lockness-ms4-t-seam — the seam in Haskell (haskell-lockness)
#   cd /code/haskell-lockness && env TMPDIR=/code/.tmp/lockness-v1/haskell-seam/ticket-owner claude --dangerously-skip-permissions --model claude-opus-5-5 --effort high
# paste: Read /home/paolino/.orch-runtime/lockness/v1/haskell-seam/brief.md and its resume.md; continue.

Seats inside each window (launched by its ticket owner):
#   commit owner: claude --dangerously-skip-permissions --model claude-sonnet-5-5 --effort high
#   auditor:      codex --dangerously-bypass-approvals-and-sandbox -C <worktree> -m gpt-6.2-sol -c model_reasoning_effort=high

# window cardano-utxo-csmt-ms4-t251-checkpoints (session lockness-v1): ticket owner of lane t251-checkpoints
# (cardano-utxo-csmt #264, lockness-ledgers #7 profile, then #250/#251/#252). Runtime root
# /home/paolino/.orch-runtime/lockness/v1/t251-checkpoints. Relaunch from /code:
#   env TMPDIR=/code/.tmp/lockness-v1/t251-checkpoints/ticket-owner claude --dangerously-skip-permissions --model claude-opus-5-5 --effort high
# then send-pointer a resume pointer naming brief.md, rulings/lane-common.md, resume.md and unread inbox notes; await '  START  '.

# windows added 2026-12-09 16:25Z (session lockness-v1), each a ticket owner launched from /code with
#   env TMPDIR=/code/.tmp/lockness-v1/<lane>/ticket-owner claude --dangerously-skip-permissions --model claude-opus-5-5 --effort high
# lockness-ms4-seam-no-sessions (lane seam-no-sessions), haskell-lockness-ms4-no-sessions (haskell-no-sessions),
# lockness-ledgers-ms4-devnet-provider (devnet-provider). Resume: send-pointer naming brief.md, rulings/lane-common.md,
# rulings/devnet-goal.md, resume.md and unread inbox notes; await '  START  '.
