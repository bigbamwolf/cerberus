#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN="${HOME}/.local/bin"

command -v python3 >/dev/null || { echo "python3 not found"; exit 1; }
command -v curl    >/dev/null || { echo "curl not found"; exit 1; }

chmod +x "${ROOT}/cerberus.sh" "${ROOT}/substrate/launch_cdp_chrome.sh" \
         "${ROOT}/tier2/run.sh" "${ROOT}/tier2/run_write.sh" "${ROOT}/tier4/run.py"
mkdir -p "$BIN" "${ROOT}/state"
ln -sf "${ROOT}/cerberus.sh" "${BIN}/cerberus"
echo "installed: ${BIN}/cerberus -> ${ROOT}/cerberus.sh"

if [ "${1:-}" = "--with-head4" ]; then
  if command -v uv >/dev/null; then
    uv venv --python 3.11 "${ROOT}/tier4/.venv"
    uv pip install --python "${ROOT}/tier4/.venv/bin/python" -r "${ROOT}/tier4/requirements.txt"
  else
    python3 -m venv "${ROOT}/tier4/.venv"
    "${ROOT}/tier4/.venv/bin/pip" install -r "${ROOT}/tier4/requirements.txt"
  fi
  echo "head 4 venv ready at ${ROOT}/tier4/.venv"
fi

case ":${PATH}:" in
  *":${BIN}:"*) ;;
  *) echo "note: add ${BIN} to your PATH" ;;
esac
echo "try: cerberus doctor"
