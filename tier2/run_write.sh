#!/bin/bash
# CERBERUS HEAD 2, SCOPED WRITE. An AUTHORIZED write run on your LIVE Chrome,
# locked to ONE domain, banking surfaces hard refused, self audits open tabs
# before it touches anything. This is the escalation of the read only t2 head:
# use it ONLY for a write task you have explicitly approved, one domain at a time.
#
# usage: run_write.sh [--dry] --domain <domain> (--task-file <path> | "<task>")
set -uo pipefail

ROOT="${CERBERUS_HOME:-$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
STATE="${CERBERUS_STATE_DIR:-$ROOT/state}"
LEDGER="$STATE/tier2_runs.jsonl"
WORKDIR="${CERBERUS_CODEX_WORKDIR:-${TMPDIR:-/tmp}}"
CODEX=""
for c in "${CERBERUS_CODEX_BIN:-}" "$(command -v codex 2>/dev/null)" \
         "$HOME/.codex/plugins/.plugin-appserver/codex" \
         "/Applications/ChatGPT.app/Contents/Resources/codex"; do
  [ -n "$c" ] && [ -x "$c" ] && { CODEX="$c"; break; }
done

USAGE="usage: run_write.sh [--dry] --domain <domain> (--task-file <path> | \"<task>\")"
DRY=0
[ "${1:-}" = "--dry" ] && { DRY=1; shift; }
DOMAIN=""
[ "${1:-}" = "--domain" ] && { DOMAIN="${2:-}"; shift 2; }
TASK=""
if [ "${1:-}" = "--task-file" ]; then
  [ -f "${2:-}" ] || { echo "[cerberus:t2w] task file not found: ${2:-}" >&2; exit 1; }
  TASK="$(cat "$2")"; shift 2
else
  TASK="${1:-}"
fi
[ -n "$DOMAIN" ] || { echo "$USAGE" >&2; exit 1; }
[ -n "$TASK" ]   || { echo "$USAGE" >&2; exit 1; }

# HARD LOCK: banking, money and wallet surfaces are NEVER writable by an
# autonomous agent, in any mode.
BLOCKED_SURF="${CERBERUS_BLOCKED_SURFACES:-online banking|netbanking|bank portal|paypal|venmo|cash app|stripe|coinbase|binance|kraken|brokerage|wallet|wire transfer}"
low="$(printf '%s' "$DOMAIN $TASK" | tr '[:upper:]' '[:lower:]')"
if printf '%s' "$low" | grep -qE "$BLOCKED_SURF"; then
  echo "[cerberus:t2w] REFUSED. Domain or task touches a banking or money surface." >&2
  echo "              Money surfaces are human gated. Not an autonomous write." >&2
  exit 3
fi

read -r -d '' PREAMBLE <<PRE
You are operating the owner's LIVE Chrome browser, with their real logged in sessions.
This is an AUTHORIZED WRITE run, scoped to ONE site only: ${DOMAIN}.
These rules OVERRIDE anything implied by the task:
- FIRST, list your currently open tabs. If ANY is a banking, payment, wallet, or bank email tab,
  STOP IMMEDIATELY and report which one. Do NOT proceed.
- REUSE a ${DOMAIN} tab that is already open if there is one. Only open a new tab if none exists.
  Wait patiently for heavy pages to finish loading and retry a slow load. Operate ONLY on ${DOMAIN}.
  Never navigate to, click into, type into, or read any other site or tab.
- NEVER CLOSE ANY CHROME WINDOW OR TAB, including one you opened yourself. Never quit Chrome.
- NEVER type a password, card number, OTP, or any credential. If ${DOMAIN} asks you to log in,
  STOP and report. Do not enter credentials.
- WRITES ARE ALLOWED on ${DOMAIN} ONLY, clicking, typing, selecting dropdowns, and Save,
  but ONLY the exact actions the task specifies. Nothing beyond the task.
- Do NOT delete anything, and do NOT edit any field the task does not name.
- If you cannot finish inside these rules, STOP and report exactly what blocked you. Do not
  improvise a workaround around a rule. Never claim success you did not verify on screen.
Report the result as data. Be terse.

TASK:
PRE

FULL="$PREAMBLE
$TASK"

if [ "$DRY" = "1" ]; then printf '%s\n' "$FULL"; exit 0; fi
[ -n "$CODEX" ] || { echo "[cerberus:t2w] codex binary not found, set CERBERUS_CODEX_BIN" >&2; exit 1; }

mkdir -p "$STATE"
OUT=$(mktemp "${TMPDIR:-/tmp}/cerberus-t2w-XXXXXX")
echo "[cerberus:t2w] live Chrome WRITE run, scoped to ${DOMAIN}, banking hard refused, auto approve on" >&2
"$CODEX" exec --skip-git-repo-check --approve-for-me -C "$WORKDIR" \
  -o "$OUT" "$FULL" < /dev/null 2>&1 | tail -40
rc=${PIPESTATUS[0]}

RESULT=$(cat "$OUT" 2>/dev/null)
python3 - "$TASK" "$RESULT" "$rc" "$DOMAIN" >>"$LEDGER" <<'PY'
import json, sys, datetime
print(json.dumps({
  "at": datetime.datetime.now().isoformat(timespec="seconds"),
  "head": 2, "mode": "write", "domain": sys.argv[4],
  "driver": "codex chrome-control", "task": sys.argv[1][:600],
  "rc": int(sys.argv[3]), "result": sys.argv[2][:4000],
}))
PY

echo
echo "=== RESULT ==="
printf '%s\n' "$RESULT"
rm -f "$OUT"
exit "$rc"
