#!/bin/sh
# Run by the ± "Show changes" button in cmux.json, in a short-lived helper tab.
# Opens the branch diff as a split beside the current pane, then closes the
# viewer from the previous click, so clicks refresh one tab instead of stacking.
# Viewers opened by anything else (claude/diff-pane-hook.sh, or you) are left
# alone. Then the helper tab closes itself.

umask 077
state="${XDG_STATE_HOME:-$HOME/.local/state}/cmux-diff-pane"
saved="$state/button.$CMUX_WORKSPACE_ID"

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

if ! opened=$(retry cmux diff --branch --focus true); then
  printf '%s\n' "$opened"
  echo 'Press Enter to close this tab.'
  read -r _
  exit
fi

old=$(cat "$saved" 2>/dev/null)
mkdir -p "$state" && chmod 700 "$state"
printf '%s' "$opened" | grep -o 'surface=surface:[0-9]*' | head -1 | cut -d= -f2 >"$saved"
"$HOME/Developer/dotfiles/cmux/diff-colors.sh" "$(cat "$saved")" 2>/dev/null

# cmux can reuse surface numbers, so only close it if it is still a diff viewer,
# and not the new one or one that belongs to a Claude session.
if [ -n "$old" ] && [ "$old" != "$(cat "$saved")" ] &&
    ! cat "$state"/*/[bt].ref 2>/dev/null | grep -qx "$old" && retry cmux tree --workspace "$CMUX_WORKSPACE_ID" |
    grep -q "$old \[browser\].*cmux-diff-viewer://"; then
  retry cmux close-surface --surface "$old" --workspace "$CMUX_WORKSPACE_ID" >/dev/null
fi
