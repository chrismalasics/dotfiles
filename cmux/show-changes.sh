#!/bin/sh
# Run by the ± "Show changes" button in cmux.json, in a short-lived helper tab.
# Opens the branch diff as a split beside the current pane. Any diff viewer
# already open in this workspace is closed first, so each click refreshes the
# one diff pane instead of stacking new ones. Then the helper tab closes itself.

# cmux 0.65.2 drops about half of all larger socket requests at random
# (manaflow-ai/cmux#21222), so socket errors are retried with a short pause.
retry() {
  n=0
  until out=$("$@" 2>&1); do
    n=$((n + 1))
    case "$out" in
      *ocket*) [ "$n" -lt 12 ] && { sleep 0.2; continue; } ;;
    esac
    printf '%s\n' "$out"
    return 1
  done
  printf '%s\n' "$out"
}

# Close diff viewers left over from earlier clicks in this workspace.
retry cmux --json tree --workspace "$CMUX_WORKSPACE_ID" 2>/dev/null |
  python3 -c '
import json, sys
try:
    tree = json.load(sys.stdin)
except ValueError:
    sys.exit()
def walk(o):
    if isinstance(o, dict):
        if str(o.get("url", "")).startswith("cmux-diff-viewer://") and o.get("ref"):
            print(o["ref"])
        for v in o.values():
            walk(v)
    elif isinstance(o, list):
        for v in o:
            walk(v)
walk(tree)' |
  while read -r ref; do
    retry cmux close-surface --surface "$ref" --workspace "$CMUX_WORKSPACE_ID" >/dev/null
  done

if ! err=$(retry cmux diff --branch --focus true); then
  printf '%s\n' "$err"
  echo 'Press Enter to close this tab.'
  read -r _
fi
