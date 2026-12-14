#!/bin/bash
# Claude Code hooks that keep cmux's built-in diff viewer open beside a Claude
# session, like cmux-hub does, but with cmux's own viewer (file tree, Viewed
# checkboxes, word wrap, comments to the agent).
#
#   diff-pane-hook.sh start        SessionStart (matcher startup|resume)
#   diff-pane-hook.sh turn-start   UserPromptSubmit: snapshot the repo
#   diff-pane-hook.sh refresh      Stop: after each Claude turn
#   diff-pane-hook.sh stop         SessionEnd
#
# Two tabs in the diff pane:
#   Branch diff  `cmux diff --branch`. cmux's viewer is a snapshot, so after
#                each turn it is replaced, but only when the diff changed.
#   Last turn    what the last Claude turn changed, including new files.
#                cmux's own "Last turn" source only works for Codex-style
#                agents, not Claude Code (as of cmux 0.65.2), so this
#                snapshots the work tree when you send a message (into a
#                throwaway git index; nothing is committed or staged) and
#                diffs it against the work tree when Claude finishes.
#                Your own edits during the turn show up too.
# Close either tab yourself and it stays closed until the next session.
# Only in cmux terminals inside a git repo. Skip with CMUX_DIFF_PANE=0.

set -u
mode="${1:-}"
input="$(cat 2>/dev/null || true)"

[ -n "${CMUX_SURFACE_ID:-}" ] || exit 0
[ "${CMUX_DIFF_PANE:-1}" = "0" ] && exit 0
case "$CMUX_SURFACE_ID" in *[!A-Za-z0-9-]*) exit 0 ;; esac

STATE="${XDG_STATE_HOME:-$HOME/.local/state}/cmux-diff-pane"
mkdir -p "$STATE"
# Per terminal: S.repo, S.log; per tab (b = branch, t = last turn):
# S.<tab>.ref (viewer surface), S.<tab>.closed; S.b.hash; S.t.base, S.t.patch
S="$STATE/$CMUX_SURFACE_ID"
LOG="$S.log"

field() { printf '%s' "$input" | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get(sys.argv[1], ""))
except Exception: pass' "$1"; }

# cmux 0.65.2 drops larger socket requests at random (manaflow-ai/cmux#21222).
retry() {
  local n=0 out
  until out=$("$@" 2>&1); do
    n=$((n + 1))
    case "$out" in *ocket*) [ "$n" -lt 12 ] && { sleep 0.2; continue; } ;; esac
    printf '%s\n' "$out"; return 1
  done
  printf '%s\n' "$out"
}

viewer_exists() {   # is surface $1 still open in this workspace?
  retry cmux tree --workspace "$CMUX_WORKSPACE_ID" | grep -q "$1 \[browser\]"
}

diff_hash() {       # changes when commits, edits or untracked files change
  ( cd "$1" || exit
    git rev-parse HEAD 2>/dev/null
    git diff HEAD --no-ext-diff 2>/dev/null
    git ls-files -o --exclude-standard -z 2>/dev/null | xargs -0 shasum 2>/dev/null
  ) | shasum | cut -c1-40
}

snapshot() {        # print a git tree id for the work tree of repo $1, untracked files included
  local idx tmp tree
  idx="$(git -C "$1" rev-parse --path-format=absolute --git-path index 2>/dev/null)" || return 1
  tmp="$(mktemp "$STATE/index.XXXXXX")" || return 1
  cp "$idx" "$tmp" 2>/dev/null   # start from git's index so only changed files are re-read
  GIT_INDEX_FILE="$tmp" git -C "$1" add -A >/dev/null 2>&1
  tree="$(GIT_INDEX_FILE="$tmp" git -C "$1" write-tree 2>/dev/null)"
  rm -f "$tmp"
  [ -n "$tree" ] && echo "$tree"
}

focused() {
  retry cmux --json identify | python3 -c 'import json,sys
try: print(json.load(sys.stdin)["focused"]["surface_ref"])
except Exception: pass'
}

open_viewer() {     # open_viewer <tab> <repo> <cmux diff args...>: open beside the Claude terminal
  local tab="$1" root="$2" out ref
  shift 2
  out="$(cd "$root" && retry cmux diff "$@" --no-focus \
          --surface "$CMUX_SURFACE_ID" --workspace "$CMUX_WORKSPACE_ID")" || {
    echo "$(date +%T) open $tab failed: $out" >>"$LOG"; return 1; }
  ref="$(printf '%s' "$out" | grep -o 'surface=surface:[0-9]*' | cut -d= -f2)"
  [ -n "$ref" ] || return 1
  echo "$ref" >"$S.$tab.ref"
}

# --no-focus isn't honoured when a viewer opens as a tab in an existing pane,
# and cmux moves focus a moment after `cmux diff` returns. So note where focus
# was before opening anything, and afterwards put it back if it landed on one
# of our viewers.
restore_focus() {   # restore_focus <surface focused before>
  local before="$1" now i
  [ -n "$before" ] || return 0
  for i in 1 2 3 4; do
    sleep 0.4
    now="$(focused)"
    [ "$now" = "$before" ] && continue
    if [ "$now" = "$(cat "$S.b.ref" 2>/dev/null)" ] || [ "$now" = "$(cat "$S.t.ref" 2>/dev/null)" ]; then
      retry cmux focus-panel --panel "$before" >/dev/null
    fi
  done
}

close_ref() {
  [ -n "$1" ] && retry cmux close-surface --surface "$1" --workspace "$CMUX_WORKSPACE_ID" >/dev/null
}

tab_wanted() {      # false once you have closed tab $1 yourself
  [ -f "$S.$1.closed" ] && return 1
  if [ -f "$S.$1.ref" ] && ! viewer_exists "$(cat "$S.$1.ref")"; then
    touch "$S.$1.closed"; rm -f "$S.$1.ref"; return 1
  fi
  return 0
}

replace_tab() {     # replace_tab <tab> <repo> <cmux diff args...>: open the new one, then close the old
  local old
  old="$(cat "$S.$1.ref" 2>/dev/null)"
  open_viewer "$@" || return 1
  close_ref "$old"
}

case "$mode" in
start)
  cwd="$(field cwd)"; [ -n "$cwd" ] || cwd="$PWD"
  root="$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)" || exit 0
  # Resumed session in a terminal that already has a viewer: keep it.
  if [ -f "$S.b.ref" ] && viewer_exists "$(cat "$S.b.ref")"; then exit 0; fi
  rm -f "$S".*.closed
  echo "$root" >"$S.repo"
  ( before="$(focused)"
    open_viewer b "$root" --branch && diff_hash "$root" >"$S.b.hash"
    restore_focus "$before" ) >>"$LOG" 2>&1 </dev/null &
  disown
  ;;

turn-start)
  # Runs before Claude starts on your message, so it must finish first.
  [ -f "$S.repo" ] && [ ! -f "$S.t.closed" ] || exit 0
  snapshot "$(cat "$S.repo")" >"$S.t.base" 2>>"$LOG" || rm -f "$S.t.base"
  ;;

refresh)
  [ -f "$S.repo" ] || exit 0
  (
    root="$(cat "$S.repo")"
    title="$(basename "$root")"
    before="$(focused)"

    if tab_wanted b; then
      new="$(diff_hash "$root")"
      if [ "$new" != "$(cat "$S.b.hash" 2>/dev/null)" ]; then
        replace_tab b "$root" --branch && echo "$new" >"$S.b.hash"
      fi
    fi

    if [ -s "$S.t.base" ] && tab_wanted t; then
      base="$(cat "$S.t.base")"; rm -f "$S.t.base"
      now="$(snapshot "$root")"
      if [ -n "$now" ]; then
        git -C "$root" diff --no-ext-diff --no-color "$base" "$now" >"$S.t.patch" 2>>"$LOG"
        if [ -s "$S.t.patch" ]; then
          replace_tab t "$root" "$S.t.patch" --title "Claude last turn — $title"
        else
          # This turn changed nothing: drop the previous turn's tab.
          close_ref "$(cat "$S.t.ref" 2>/dev/null)"; rm -f "$S.t.ref"
        fi
      fi
    fi
    restore_focus "$before"
  ) >>"$LOG" 2>&1 </dev/null &
  disown
  ;;

stop)
  [ "$(field reason)" = "clear" ] && exit 0   # /clear: same terminal carries on
  for tab in b t; do close_ref "$(cat "$S.$tab.ref" 2>/dev/null)"; done
  rm -f "$S".*.ref "$S".*.closed "$S.repo" "$S.b.hash" "$S.t.base" "$S.t.patch"
  ;;
esac
exit 0
