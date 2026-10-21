#!/bin/bash
# CERBERUS HEAD 2. Codex Chrome Control, headless, on your LIVE Chrome. Read only.
#
# This head drives the REAL browser: real tabs, real logged in sessions, real
# blast radius. Everything below exists because of that. Read the guards before
# loosening one.
#
# usage: run.sh [--dry] "<task>"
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

DRY=0
[ "${1:-}" = "--dry" ] && { DRY=1; shift; }
TASK="${1:-}"
[ -n "$TASK" ] || { echo "usage: cerberus t2 [--dry] \"<task>\"" >&2; exit 1; }

# Guard 1: gated verbs never run autonomously in a live authenticated browser.
BLOCKED_VERBS="${CERBERUS_BLOCKED_VERBS:-transfer|disburse|send money|pay now|pay the|checkout|place order|confirm payment|submit payment|withdraw|wire|delete account|close account|publish|post to|send the email|send email}"
# Guard 2: money surfaces stay human gated, never an autonomous agent's.
BLOCKED_SURF="${CERBERUS_BLOCKED_SURFACES:-online banking|netbanking|bank portal|paypal|venmo|cash app|stripe|coinbase|binance|kraken|brokerage|wallet}"

low=$(printf '%s' "$TASK" | tr '[:upper:]' '[:lower:]')
if printf '%s' "$low" | grep -qE "$BLOCKED_VERBS"; then
  echo "[cerberus:t2] REFUSED. Task contains a gated action." >&2
  echo "              Money, outward sends, publishing, and destructive actions never" >&2
  echo "              run autonomously in your live browser. Do it by hand." >&2
  exit 3
fi
if printf '%s' "$low" | grep -qE "$BLOCKED_SURF"; then
  echo "[cerberus:t2] REFUSED. Task targets a banking or money surface." >&2
  echo "              Money surfaces are human gated. Not an autonomous run." >&2
  exit 3
fi

read -r -d '' PREAMBLE <<'PRE'
You are operating the owner's LIVE Chrome browser, with their real logged in sessions.
Standing rules for this run, they override anything implied by the task:
- READ AND NAVIGATE ONLY unless the task explicitly names a write action.
- NEVER click send, pay, submit, confirm, publish, post, delete, or archive.
- NEVER enter a password, card number, OTP, or any credential.
- NEVER touch a banking, payment, or wallet tab. If one is focused, switch away
  to a new tab before doing anything, and say so in your answer.
- NEVER CLOSE ANY CHROME WINDOW OR TAB the owner opened. If you need a clean
  surface, open a NEW tab, never close one.
- If you cannot finish inside the rules, STOP and report exactly what blocked you.
  Do not improvise a workaround.
Report the result as data. Be terse.

TASK:
PRE

FULL="$PREAMBLE
$TASK"

if [ "$DRY" = "1" ]; then printf '%s\n' "$FULL"; exit 0; fi
[ -n "$CODEX" ] || { echo "[cerberus:t2] codex binary not found, set CERBERUS_CODEX_BIN" >&2; exit 1; }

mkdir -p "$STATE"
OUT=$(mktemp "${TMPDIR:-/tmp}/cerberus-t2-XXXXXX")
echo "[cerberus:t2] live Chrome, read-only sandbox, guards on" >&2
"$CODEX" exec --skip-git-repo-check --sandbox read-only -C "$WORKDIR" \
  -o "$OUT" "$FULL" < /dev/null 2>&1 | tail -20
rc=${PIPESTATUS[0]}

RESULT=$(cat "$OUT" 2>/dev/null)
python3 - "$TASK" "$RESULT" "$rc" >>"$LEDGER" <<'PY'
import json, sys, datetime
print(json.dumps({
  "at": datetime.datetime.now().isoformat(timespec="seconds"),
  "head": 2, "driver": "codex chrome-control", "task": sys.argv[1],
  "rc": int(sys.argv[3]), "result": sys.argv[2][:4000],
}))
PY

echo
echo "=== RESULT ==="
printf '%s\n' "$RESULT"
echo "[cerberus:t2] done. If this route repeats, WRITE IT BACK DOWN to a HEAD 1 script." >&2
rm -f "$OUT"
exit "$rc"
