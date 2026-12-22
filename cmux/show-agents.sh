#!/bin/sh
# Run by the "Agents panel" button in cmux.json, in a short-lived helper tab.
# Refreshes the file list, then shows the agents panel in the right sidebar.
# The helper tab closes itself.

fail() {
  printf '%s\n' "$1" 'Press Enter to close this tab.'
  read -r _
  exit 1
}

out=$("$HOME/Developer/dotfiles/cmux/agent_panel.py" --refresh 2>&1) || fail "$out"

# cmux 0.65.2 drops socket requests at random (manaflow-ai/cmux#21222), so retry.
n=0
until out=$(cmux right-sidebar set custom agents --no-focus 2>&1); do
  n=$((n + 1))
  case "$out" in
    *ocket*) [ "$n" -lt 12 ] && { sleep 0.2; continue; } ;;
  esac
  fail "$out"
done
