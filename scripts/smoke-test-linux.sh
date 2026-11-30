#!/usr/bin/env bash
# Launches a packaged Linux build and checks that it starts cleanly.
#
#   scripts/smoke-test-linux.sh <build dir>     (e.g. build/linux/x64/release/bundle)
#
# Needs a display (run it under `xvfb-run -a` on CI). Passes when, after
# START_WAIT seconds, the app has created its data folder and settings, is
# still running, logged no unhandled Dart exception and wrote no crash log.
# Uses throwaway XDG dirs, so a real library is never touched.
set -euo pipefail

BUILD_DIR=${1:?usage: smoke-test-linux.sh <build dir>}
START_WAIT=${START_WAIT:-20}

BIN=$(find "$BUILD_DIR" -maxdepth 1 -type f -executable ! -name "*.so*" | head -n1)
if [ -z "$BIN" ]; then
  echo "No executable found in $BUILD_DIR"
  exit 1
fi

SANDBOX=$(mktemp -d)
export XDG_DATA_HOME="$SANDBOX/data" XDG_CACHE_HOME="$SANDBOX/cache" XDG_CONFIG_HOME="$SANDBOX/config"
mkdir -p "$XDG_DATA_HOME" "$XDG_CACHE_HOME" "$XDG_CONFIG_HOME"

echo "Starting $BIN"
"$BIN" > "$SANDBOX/stdout.log" 2>&1 &
PID=$!
trap 'kill "$PID" 2>/dev/null || true; rm -rf "$SANDBOX"' EXIT

for _ in $(seq "$START_WAIT"); do
  kill -0 "$PID" 2>/dev/null || break
  sleep 1
done

DATA="$XDG_DATA_HOME/QuickeR"
show_logs() {
  echo "--- app stdout/stderr"; cat "$SANDBOX/stdout.log"
  for log in "$DATA"/logs/crash-*.log; do
    [ -f "$log" ] && { echo "--- $log"; cat "$log"; }
  done
  echo "---"
}

FAILED=0
if ! kill -0 "$PID" 2>/dev/null; then
  wait "$PID" && code=0 || code=$?
  echo "::error::The app exited during startup (exit code $code)."
  FAILED=1
fi
if [ ! -f "$DATA/settings.json" ] || [ ! -d "$DATA/qr_codes" ]; then
  echo "::error::The app did not create its data folder and settings."
  FAILED=1
fi
if grep -q "Unhandled Exception" "$SANDBOX/stdout.log"; then
  echo "::error::The app logged an unhandled exception."
  FAILED=1
fi
if compgen -G "$DATA/logs/crash-*.log" > /dev/null; then
  echo "::error::The app wrote a crash log."
  FAILED=1
fi

show_logs
if [ "$FAILED" -ne 0 ]; then
  exit 1
fi
echo "The app started and is running cleanly."
