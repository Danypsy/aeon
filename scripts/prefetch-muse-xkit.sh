#!/usr/bin/env bash
# Pre-fetch muse-xkit results OUTSIDE the Claude sandbox.
# Called by .github/workflows/aeon.yml as scripts/prefetch-*.sh <skill> <var>.
set -euo pipefail

SKILL="${1:-}"
VAR="${2:-}"

[ "$SKILL" = "muse-xkit" ] || exit 0

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INSTALL_DIR="$ROOT/.xkit/muse-xkit"
CACHE_DIR="$ROOT/.xkit-cache"
XKit="$INSTALL_DIR/scripts/xkit.py"
OUTPUT="$CACHE_DIR/muse-xkit.json"
LOG="$CACHE_DIR/muse-xkit.log"

mkdir -p "$ROOT/.xkit" "$CACHE_DIR"

write_error() {
  local message="$1"
  python3 - "$OUTPUT" "$message" <<'PY'
import json
import sys

path, message = sys.argv[1], sys.argv[2]
payload = {
    "schema_version": 1,
    "command": "error",
    "ok": False,
    "channel": "none",
    "elapsed_seconds": 0,
    "error": message,
    "data": {"text": message, "lines": [message]},
}
with open(path, "w", encoding="utf-8") as handle:
    json.dump(payload, handle, ensure_ascii=False, indent=2)
PY
}

if [ ! -f "$XKit" ]; then
  echo "muse-xkit-prefetch: installing muse-xkit v3.0.1"
  if ! git clone --quiet --depth 1 --branch v3.0.1 \
    https://github.com/Jonnyhlkw/muse-xkit.git "$INSTALL_DIR"; then
    write_error "failed to clone muse-xkit v3.0.1"
    exit 0
  fi
fi

CMD="status"
TARGET=""
REGION=""
PLATFORM="weibo"

case "$VAR" in
  "") ;;
  status) ;;
  read\ *) CMD="read"; TARGET="${VAR#read }" ;;
  comments\ *) CMD="comments"; TARGET="${VAR#comments }" ;;
  scrape\ *) CMD="scrape"; TARGET="${VAR#scrape }" ;;
  search\ *) CMD="search"; TARGET="${VAR#search }" ;;
  trends) CMD="trends" ;;
  trends\ *) CMD="trends"; REGION="${VAR#trends }" ;;
  hot) CMD="hot" ;;
  hot\ *) CMD="hot"; PLATFORM="${VAR#hot }" ;;
  watch\ *) CMD="watch"; TARGET="${VAR#watch }" ;;
  user\ *) CMD="user"; TARGET="${VAR#user }" ;;
  followers\ *) CMD="followers"; TARGET="${VAR#followers }" ;;
  following\ *) CMD="following"; TARGET="${VAR#following }" ;;
  thread\ *) CMD="thread"; TARGET="${VAR#thread }" ;;
  media\ *) CMD="media"; TARGET="${VAR#media }" ;;
  search-users\ *) CMD="search-users"; TARGET="${VAR#search-users }" ;;
  batch\ *) CMD="batch"; TARGET="${VAR#batch }" ;;
  http://*|https://*) CMD="read"; TARGET="$VAR" ;;
  @*) CMD="user"; TARGET="${VAR#@}" ;;
  *) CMD="search"; TARGET="$VAR" ;;
esac

run_xkit() {
  local rc=0
  XKIT_STATE="$CACHE_DIR/xkit-state.json" \
    python3 "$XKit" "$@" --json >"$OUTPUT" 2>"$LOG" || rc=$?

  if ! python3 -m json.tool "$OUTPUT" >/dev/null 2>&1; then
    write_error "xkit returned invalid JSON (exit $rc)"
    return
  fi

  echo "muse-xkit-prefetch: saved $OUTPUT (command=$CMD exit=$rc)"
}

case "$CMD" in
  status) run_xkit status ;;
  read) run_xkit read "$TARGET" ;;
  comments) run_xkit comments "$TARGET" --count 20 --pages 3 ;;
  scrape) run_xkit scrape "${TARGET#@}" --count 20 ;;
  search) run_xkit search "$TARGET" --count 10 ;;
  trends)
    if [ -n "$REGION" ]; then
      run_xkit trends --region "$REGION" --count 20
    else
      run_xkit trends --count 20
    fi
    ;;
  hot) run_xkit hot "$PLATFORM" --count 20 ;;
  watch)
    if [ -z "$TARGET" ]; then
      write_error "watch requires at least one keyword"
    else
      read -r -a KEYWORDS <<< "$TARGET"
      run_xkit watch "${KEYWORDS[@]}" --count 20
    fi
    ;;
  user) run_xkit user "${TARGET#@}" ;;
  followers) run_xkit followers "${TARGET#@}" --count 20 ;;
  following) run_xkit following "${TARGET#@}" --count 20 ;;
  thread) run_xkit thread "$TARGET" --count 50 ;;
  media) run_xkit media "$TARGET" --count 20 ;;
  search-users) run_xkit search-users "$TARGET" --count 10 ;;
  batch) run_xkit batch "$TARGET" --delay 0.5 ;;
esac

exit 0
