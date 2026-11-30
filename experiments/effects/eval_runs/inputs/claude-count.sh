#!/bin/bash
# Counting shim for Sigil's claude-cc adapter (SIGIL_CLAUDE_BIN). Logs one line per
# call (time, model, cap) and refuses past CLAUDE_COUNT_CAP so the budget holds.
LOG="${CLAUDE_COUNT_LOG:-$SCRATCH/eval/claude_calls.log}"
CAP="${CLAUDE_COUNT_CAP:-30}"
model=default; prev=""
for a in "$@"; do [ "$prev" = "--model" ] && model="$a"; prev="$a"; done
case " $* " in *" -p "*) ;; *) exec "/Users/srisatyavinay/.local/bin/claude" "$@";; esac   # --version etc: not a model call
n=$(( $(cat "$LOG" 2>/dev/null | wc -l) + 1 ))
if [ "$n" -gt "$CAP" ]; then echo "$(date +%H:%M:%S) REFUSED $model (cap $CAP)" >> "$LOG.refused"; echo "claude-count: call cap $CAP reached" >&2; exit 1; fi
echo "$(date +%H:%M:%S) $n $model" >> "$LOG"
set -o pipefail
mkdir -p "$LOG.d"
"/Users/srisatyavinay/.local/bin/claude" "$@" | tee "$LOG.d/$n.out"
exit ${PIPESTATUS[0]}
