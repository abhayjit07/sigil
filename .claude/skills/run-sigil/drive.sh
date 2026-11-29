#!/usr/bin/env bash
# drive.sh: one handle on every Sigil surface an agent needs. Run from the repo root.
#
#   drive.sh cli <args...>        the CLI (./sigil) with an isolated SIGIL_HOME, no daemon/server auto-start
#   drive.sh lower <file.agir>    transpile_ir -> .jac -> jac check  (direct compiler invocation, no CLI boot)
#   drive.sh up                   start the Observatory on :8199 in the background, wait until it answers
#   drive.sh api <walker> [json]  POST /walker/<walker> on the running Observatory, pretty-print reports[0]
#   drive.sh shot [route...]      screenshot Observatory routes (e.g. / /dashboard /library) + dump page text
#   drive.sh down                 stop the Observatory started by `up`
#
# State: SIGIL_HOME defaults to $TMPDIR/sigil-drive-home so ~/.sigil (secrets, auth,
# logs, pidfiles) is never touched. The GRAPH is not relocatable: it lives in
# <repo>/.jac/ (gitignored) whatever you do. See SKILL.md.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
cd "$ROOT"
TMP="${TMPDIR:-/tmp}"; TMP="${TMP%/}"
export SIGIL_HOME="${SIGIL_HOME:-$TMP/sigil-drive-home}"
mkdir -p "$SIGIL_HOME"
OBS="${SIGIL_OBS:-http://127.0.0.1:8199}"
LOG="$TMP/sigil-drive-serve.log"
PIDF="$TMP/sigil-drive-serve.pid"

cmd="${1:-help}"; shift || true
case "$cmd" in
  cli)
    SIGIL_NO_DAEMON=1 SIGIL_NO_SERVE=1 exec ./sigil "$@" ;;
  lower)
    [ $# -ge 1 ] || { echo "usage: drive.sh lower <file.agir> [out.jac]" >&2; exit 2; }
    # jac cannot load a module under a dot-directory (`.claude/` becomes the
    # module name `_jac_app_<hash>..claude`, even with --no-takeover), so stage
    # the driver at the repo root under the already-gitignored `_driver_*.jac`.
    cp "$HERE/lower.jac" "$ROOT/_driver_lower.jac"
    out="${2:-$TMP/$(basename "${1%.*}" | tr - _).jac}"
    exec jac run --no-serve "$ROOT/_driver_lower.jac" -- "$1" "$out" ;;
  up)
    if curl -s -o /dev/null "$OBS/"; then echo "already up: $OBS"; exit 0; fi
    SIGIL_NO_DAEMON=1 nohup ./sigil serve > "$LOG" 2>&1 &
    echo $! > "$PIDF"
    echo "starting (log: $LOG) ... first boot builds the web client: 3-10 min"
    for _ in $(seq 1 240); do
      if curl -s -o /dev/null "$OBS/"; then echo "up: $OBS"; exit 0; fi
      kill -0 "$(cat "$PIDF")" 2>/dev/null || { echo "server died:"; tail -30 "$LOG"; exit 1; }
      sleep 5
    done
    echo "timed out after 20 min"; tail -20 "$LOG"; exit 1 ;;
  api)
    w="${1:?usage: drive.sh api <walker> [json]}"; body="${2:-{\}}"
    curl -sS -X POST "$OBS/walker/$w" -H "Content-Type: application/json" -d "$body" \
    | python3 -c '
import sys, json
d = json.load(sys.stdin)
if not d.get("ok", True): print("ERROR:", d.get("error")); sys.exit(1)
reps = (((d.get("data") or {}).get("result") or {}).get("reports")) or [d]
print(json.dumps(reps[0] if reps else d, indent=2, ensure_ascii=False)[:4000])' ;;
  shot)
    exec node "$HERE/shot.mjs" "$@" ;;
  down)
    # `./sigil serve` execs jac, which forks the real server (jac run --serve
    # ... observatory.jac). Killing the pid from `up` leaves that child bound
    # to :8199, so kill whatever listens on the port too.
    [ -f "$PIDF" ] && kill "$(cat "$PIDF")" 2>/dev/null || true
    port="${OBS##*:}"; port="${port%%/*}"
    for p in $(lsof -tiTCP:"$port" -sTCP:LISTEN 2>/dev/null); do kill "$p" 2>/dev/null || true; done
    rm -f "$PIDF"; sleep 1
    curl -s -o /dev/null "$OBS/" && echo "still up?" || echo "down" ;;
  *)
    sed -n '2,10p' "$0" ;;
esac
