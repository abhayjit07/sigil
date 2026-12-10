#!/bin/bash
# Counting shim for Sigil's claude-cc adapter (set SIGIL_CLAUDE_BIN to this file).
# Logs one line per model call (time, n, model) to $CLAUDE_COUNT_LOG, saves the
# call's raw stream-json to $CLAUDE_COUNT_LOG.d/<n>.out (for token counts), and
# refuses calls past $CLAUDE_COUNT_CAP so a looping slot cannot drain the plan.
REAL="${CLAUDE_REAL:-$HOME/.local/bin/claude}"
LOG="${CLAUDE_COUNT_LOG:?set CLAUDE_COUNT_LOG}"
CAP="${CLAUDE_COUNT_CAP:-15}"
model=default; prev=""
for a in "$@"; do [ "$prev" = "--model" ] && model="$a"; prev="$a"; done
case " $* " in *" -p "*) ;; *) exec "$REAL" "$@";; esac   # --version etc: not a model call
mkdir -p "$LOG.d"
# atomic-enough numbering for concurrent calls (live parallel runs): a lock dir
while ! mkdir "$LOG.lock" 2>/dev/null; do sleep 0.01; done
n=$(( $(cat "$LOG" 2>/dev/null | wc -l) + 1 ))
if [ "$n" -gt "$CAP" ]; then rmdir "$LOG.lock"; echo "$(date +%H:%M:%S) REFUSED $model (cap $CAP)" >> "$LOG.refused"; echo "claude-count: call cap $CAP reached" >&2; exit 1; fi
echo "$(date +%H:%M:%S) $n $model" >> "$LOG"
rmdir "$LOG.lock"
set -o pipefail
"$REAL" "$@" | tee "$LOG.d/$n.out"
exit ${PIPESTATUS[0]}
