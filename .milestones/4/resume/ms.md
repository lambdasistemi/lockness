# Resume brief for the desk of milestone 4

1. Load orchestrator-contract, milestone-orchestrator, context-compiler, worker-protocol, tmux-orchestrator.
2. Desk root /home/paolino/.orch-runtime/lockness/v1: read brief.md, the tail of STATUS.md, rulings/, watch/roots.txt, watch/prs.txt.
3. For each lane in watch/roots.txt, compare its STATUS.md tail with the desk's last CONSUMED line for it; act on every newer actionable line (questions, MERGE-READY, COMPLETE) before waiting. Answers written before a lane's wait started are not reported to it: check for unacknowledged answers (no RESUMED) and point the lane at them.
4. Re-arm the desk watcher as a 30-minute Monitor: `( DESK_ROOT=$D $D/watch/desk-watch.sh ) &` plus a wait-channels loop on the desk root filtered to ANSWER/NOTE. Never pkill -f the watcher from inside the Monitor command: it kills itself.
5. Open at snapshot 20:40Z: operator decision on the Claude weekly limit (96%); operator questions on #35's acceptance items and the dirty llm-settings tree.
6. Next desk actions: grant PR 47's merge slot when MERGE-READY arrives (verify checks, signatures, vocabulary); then write haskell-seam the corpus note (merge SHA and corpus path) so S1 codec starts; when #242 merges, note ledgers-t1-sizing the revision to pin; when PR 48 (seam page, decisions.md) merges, note model-lean that its docs slice may start. PR 49 (lean/ only) may merge before PR 48.
