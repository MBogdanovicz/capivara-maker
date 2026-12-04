#!/usr/bin/env bash
# Runs gdlint and the headless tests with short output: only failures, script
# errors and the summary line are printed. Exit code 0 when everything passes.
#
# Usage: tools/dev/run_checks.sh [--lint] [--tests] [--verbose]
#   (no flags = both). GODOT_BIN overrides the Godot binary, e.g. on a desktop
#   with Flatpak: GODOT_BIN="flatpak run org.godotengine.Godot".
# In a cloud container without Godot it downloads GODOT_VERSION to ~/godot.
set -uo pipefail
cd "$(dirname "$0")/../.."

GODOT_VERSION="${GODOT_VERSION:-4.7.2}"
run_lint=0; run_tests=0; verbose=0
for arg in "$@"; do
  case "$arg" in
    --lint) run_lint=1 ;;
    --tests) run_tests=1 ;;
    --verbose) verbose=1 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done
if [[ $run_lint == 0 && $run_tests == 0 ]]; then run_lint=1; run_tests=1; fi
status=0

if [[ $run_lint == 1 ]]; then
  if ! command -v gdlint >/dev/null; then
    pip install -q "gdtoolkit==4.*" >/dev/null 2>&1 || { echo "lint: could not install gdtoolkit"; status=1; }
  fi
  if command -v gdlint >/dev/null; then
    if out=$(gdlint scripts tests 2>&1); then
      echo "lint: ok"
    else
      echo "$out" | grep -v "^Failure" ; status=1
    fi
  fi
fi

find_godot() {
  if [[ -n "${GODOT_BIN:-}" ]]; then echo "$GODOT_BIN"; return; fi
  if command -v godot >/dev/null; then echo godot; return; fi
  if [[ -x "$HOME/godot/godot" ]]; then echo "$HOME/godot/godot"; return; fi
  local zip="/tmp/godot-$GODOT_VERSION.zip"
  curl -fsSL -o "$zip" \
    "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip" \
    && mkdir -p "$HOME/godot" && unzip -qo "$zip" -d "$HOME/godot" \
    && mv "$HOME/godot/Godot_v${GODOT_VERSION}-stable_linux.x86_64" "$HOME/godot/godot" \
    && echo "$HOME/godot/godot"
}

if [[ $run_tests == 1 ]]; then
  godot=$(find_godot) || true
  if [[ -z "$godot" ]]; then
    echo "tests: Godot not found and download failed"; exit 1
  fi
  $godot --headless --path . --import >/tmp/capivara-import.log 2>&1
  log=/tmp/capivara-tests.log
  timeout 300 $godot --headless --path . --fixed-fps 60 res://tests/physics_tests.tscn >"$log" 2>&1
  if [[ $verbose == 1 ]]; then cat "$log"; fi
  # Script errors can leave the summary green, so they fail the run too (like CI).
  errors=$(grep -hE "SCRIPT ERROR|Parse Error|Failed to load" /tmp/capivara-import.log "$log" | sort -u)
  if [[ -n "$errors" ]]; then echo "$errors" | head -20; status=1; fi
  grep -E "^FAIL" "$log"
  summary=$(grep -E "checks passed" "$log" || echo "tests: no summary (crash or timeout?), see $log")
  echo "$summary"
  [[ "$summary" == *", 0 failed" ]] || status=1
fi
exit $status
