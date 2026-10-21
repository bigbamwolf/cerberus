#!/bin/bash
# CERBERUS operator CLI. Four heads, one gate.
set -uo pipefail

SELF="${BASH_SOURCE[0]}"
while [ -L "$SELF" ]; do
  DIR="$(cd -P "$(dirname "$SELF")" && pwd)"
  SELF="$(readlink "$SELF")"
  [[ "$SELF" != /* ]] && SELF="$DIR/$SELF"
done
ROOT="${CERBERUS_HOME:-$(cd -P "$(dirname "$SELF")" && pwd)}"

LAUNCHER="$ROOT/substrate/launch_cdp_chrome.sh"
T2_RUN="$ROOT/tier2/run.sh"
T2W_RUN="$ROOT/tier2/run_write.sh"
T4_PY="${CERBERUS_T4_PYTHON:-$ROOT/tier4/.venv/bin/python}"
T4_RUN="$ROOT/tier4/run.py"
PORT_DEFAULT="${CERBERUS_PORT:-9222}"

codex_bin() {
  for c in "${CERBERUS_CODEX_BIN:-}" "$(command -v codex 2>/dev/null)" \
           "$HOME/.codex/plugins/.plugin-appserver/codex" \
           "/Applications/ChatGPT.app/Contents/Resources/codex"; do
    [ -n "$c" ] && [ -x "$c" ] && { echo "$c"; return 0; }
  done
  return 1
}
cdp_up() { curl -sf "http://127.0.0.1:${1}/json/version" >/dev/null 2>&1; }

cmd_doctor() {
  local fails=0
  echo "CERBERUS doctor"
  echo

  echo "HEAD 1  playwright            known flow, deterministic, cron safe"
  if python3 -c "import playwright" 2>/dev/null; then
    printf '  [ OK ] playwright %s\n' "$(python3 -m pip show playwright 2>/dev/null | awk '/^Version/{print $2}')"
  else
    printf '  [FAIL] playwright not importable (pip install playwright)\n'; fails=$((fails+1))
  fi
  [ -x "$LAUNCHER" ] && printf '  [ OK ] cdp launcher present\n' \
                     || { printf '  [FAIL] cdp launcher missing\n'; fails=$((fails+1)); }

  echo
  echo "HEAD 2  codex chrome-control  LIVE Chrome, real session, lowest detectability"
  if cb=$(codex_bin); then
    printf '  [ OK ] codex cli at %s\n' "${cb/#$HOME/~}"
    plugins=$("$cb" plugin list 2>/dev/null)
    if printf '%s' "$plugins" | grep -E '^chrome@openai-bundled[[:space:]]+installed, enabled' >/dev/null; then
      printf '  [ OK ] chrome@openai-bundled installed and enabled\n'
    else
      printf '  [WARN] chrome plugin not enabled in codex\n'
    fi
  else
    printf '  [FAIL] codex cli not found (set CERBERUS_CODEX_BIN)\n'; fails=$((fails+1))
  fi
  [ -x "$T2_RUN" ] && printf '  [ OK ] guards armed (money, outward send, destructive, bank surfaces)\n' \
                   || { printf '  [FAIL] tier2 runner missing\n'; fails=$((fails+1)); }

  echo
  echo "HEAD 3  agent-browser         DOM drifted, the calling agent is the loop, no api key"
  if command -v agent-browser >/dev/null 2>&1; then
    printf '  [ OK ] %s\n' "$(agent-browser --version 2>&1 | head -1)"
    agent-browser doctor >/dev/null 2>&1 \
      && printf '  [ OK ] agent-browser doctor clean\n' \
      || printf '  [WARN] agent-browser doctor reported issues\n'
  else
    printf '  [FAIL] agent-browser not on PATH\n'; fails=$((fails+1))
  fi

  echo
  echo "HEAD 4  browser-use           route unknown, autonomous, last resort"
  if [ -x "$T4_PY" ]; then
    printf '  [ OK ] browser-use %s (isolated venv)\n' \
      "$("$T4_PY" -c 'import importlib.metadata as m;print(m.version("browser-use"))' 2>/dev/null)"
  else
    printf '  [FAIL] tier4 venv missing (see README, Head 4 setup)\n'; fails=$((fails+1))
  fi
  if [ -n "${ANTHROPIC_API_KEY:-}${OPENAI_API_KEY:-}${GOOGLE_API_KEY:-}" ]; then
    printf '  [ OK ] llm key present in env\n'
  else
    printf '  [INFO] dormant, no llm key in env. Export one to arm Head 4.\n'
  fi

  echo
  echo "SUBSTRATE  cdp (heads 1, 3, 4)"
  if cdp_up "$PORT_DEFAULT"; then
    printf '  [ OK ] cdp live on %s\n' "$PORT_DEFAULT"
  else
    printf '  [INFO] cdp down on %s. raise it: cerberus up\n' "$PORT_DEFAULT"
  fi
  printf '  [INFO] head 2 needs no substrate, it rides your live Chrome\n'

  echo
  [ "$fails" -eq 0 ] && echo "Summary: all heads armed." || echo "Summary: $fails FAIL."
  return "$fails"
}

cmd_up() {
  local port="${1:-$PORT_DEFAULT}"
  cdp_up "$port" && { echo "[cerberus] cdp already live on $port"; return 0; }
  echo "[cerberus] raising substrate on port $port"
  bash "$LAUNCHER" "$port"
}
cmd_down() {
  local port="${1:-$PORT_DEFAULT}"
  pkill -f -- "--remote-debugging-port=$port" 2>/dev/null \
    && echo "[cerberus] substrate on $port torn down" \
    || echo "[cerberus] nothing listening on $port"
}
cmd_t2() { exec "$T2_RUN" "$@"; }
cmd_t2w() { exec "$T2W_RUN" "$@"; }
cmd_t3() {
  command -v agent-browser >/dev/null 2>&1 || { echo "[cerberus] HEAD 3 not installed" >&2; exit 1; }
  cdp_up "$PORT_DEFAULT" && agent-browser connect "$PORT_DEFAULT" >/dev/null 2>&1
  exec agent-browser "$@"
}
cmd_t4() {
  [ -x "$T4_PY" ] || { echo "[cerberus] HEAD 4 venv missing" >&2; exit 1; }
  if [ -z "${ANTHROPIC_API_KEY:-}${OPENAI_API_KEY:-}${GOOGLE_API_KEY:-}" ]; then
    echo "[cerberus] HEAD 4 is dormant. Export ANTHROPIC_API_KEY, OPENAI_API_KEY or GOOGLE_API_KEY to arm." >&2
    exit 2
  fi
  cdp_up "$PORT_DEFAULT" || cmd_up "$PORT_DEFAULT"
  exec "$T4_PY" "$T4_RUN" --cdp "http://127.0.0.1:$PORT_DEFAULT" "$@"
}

case "${1:-doctor}" in
  doctor) shift; cmd_doctor "$@" ;;
  up)     shift; cmd_up "$@" ;;
  down)   shift; cmd_down "$@" ;;
  t2)     shift; cmd_t2 "$@" ;;
  t2w)    shift; cmd_t2w "$@" ;;
  t3)     shift; cmd_t3 "$@" ;;
  t4)     shift; cmd_t4 "$@" ;;
  *) echo "CERBERUS. Four heads, one gate."
     echo "usage: cerberus {doctor|up [port]|down [port]|t2 [--dry] \"<task>\"|t2w [--dry] --domain <d> (--task-file <f>|\"<task>\")|t3 <agent-browser args>|t4 \"<goal>\"}"
     echo "  t2 = codex chrome-control, read only (LIVE Chrome)   t2w = scoped write on one domain"
     echo "  t3 = agent-browser   t4 = browser-use"
     exit 1 ;;
esac
