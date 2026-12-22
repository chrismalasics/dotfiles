#!/bin/bash
# Claude Code hooks that keep cmux's built-in diff viewer open beside a Claude
# session (file tree, Viewed checkboxes, word wrap, comments to the agent).
# Off unless the session is started with CMUX_DIFF_PANE=1, so agents can run
# without a diff updating beside them. The ± toolbar button (cmux/show-changes.sh)
# opens the branch diff when you want it.
#
#   diff-pane-hook.sh start        SessionStart (matcher startup|resume)
#   diff-pane-hook.sh turn-start   UserPromptSubmit: snapshot the repo
#   diff-pane-hook.sh refresh      Stop: after each Claude turn
#   diff-pane-hook.sh stop         SessionEnd
#
# Two tabs in the diff pane:
#   Branch diff       `cmux diff --branch`. cmux's viewer is a snapshot, so
#                     after each turn it is replaced, but only when the diff
#                     changed.
#   Claude last turn  what the last Claude turn changed, including new files.
#                     cmux's own "Last turn" source only works for Codex-style
#                     agents, not Claude Code (as of cmux 0.65.2), so this
#                     snapshots the work tree when you send a message and diffs
#                     it against the work tree when Claude finishes. Your own
#                     edits during the turn show up too.
# Close either tab yourself and it stays closed until the next session.
# Only in cmux terminals inside a git repo.
#
# Snapshots never touch the repo: the index and the git objects they need go in
# this script's own state folder, readable only by you and deleted when the
# session ends. To keep prompts fast, untracked files over 5 MB are left out, and
# there is no Claude last turn tab while the rest add up to more than 50 MB.

set -u
umask 077
mode="${1:-}"

[ -n "${CMUX_SURFACE_ID:-}" ] || exit 0
[ "${CMUX_DIFF_PANE:-}" = "0" ] && exit 0
# Only an opted-in session starts panes. One that already has them keeps them
# until it ends, so its tabs still get refreshed and closed.
opted_in() { [ "${CMUX_DIFF_PANE:-}" = "1" ]; }
[ "$mode" != start ] || opted_in || exit 0
case "$CMUX_SURFACE_ID" in *[!A-Za-z0-9-]*) exit 0 ;; esac

STATE="${XDG_STATE_HOME:-$HOME/.local/state}/cmux-diff-pane"
MAX_FILE=5242880
MAX_TOTAL=52428800

# Look only at the repo the session is in, and never write to it: no index
# refresh, no repo hooks, no file watcher.
unset $(git rev-parse --local-env-vars 2>/dev/null)
export GIT_OPTIONAL_LOCKS=0
repo_git() {
  git -c core.hooksPath=/dev/null -c core.fsmonitor=false -c core.splitIndex=false -C "$root" "$@"
}

# ---- which Claude session is this? -------------------------------------------
# Each session gets its own folder, $STATE/<terminal>_<claude pid>_<random>, so a
# `claude` run inside another session can't disturb the outer one's panes.

is_claude() {       # is process $1 a running Claude Code?
  case "$(ps -o comm= -p "$1" 2>/dev/null)" in
    claude|*/claude|*/claude/versions/*) return 0 ;;
  esac
  return 1
}

has_ended() {       # is Claude process $1 definitely gone? (0 = it was never identified)
  [ "$1" = 0 ] && return 1
  kill -0 "$1" 2>/dev/null || return 0
  [ -n "$(ps -o comm= -p "$1" 2>/dev/null)" ] && ! is_claude "$1"
}

claude_pid() {      # nearest Claude Code above this script, or 0 if not found
  local p=$PPID
  while [ "${p:-0}" -gt 1 ]; do
    is_claude "$p" && { echo "$p"; return; }
    p="$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')"
  done
  echo 0
}

# ---- cmux --------------------------------------------------------------------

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

viewer_state() {    # is $1 an open diff viewer? prints open, gone or unknown
  local out
  out="$(retry cmux tree --workspace "$CMUX_WORKSPACE_ID")" || { echo unknown; return; }
  case "$out" in *surface:*) ;; *) echo unknown; return ;; esac
  case "$(printf '%s\n' "$out" | grep "$1 \[browser\]")" in
    *cmux-diff-viewer://*) echo open ;;
    "") echo gone ;;
    *://*) echo gone ;;     # number now used by an ordinary browser tab
    *) echo unknown ;;
  esac
}

close_ref() {       # close viewer $1, but never anything that isn't a diff viewer
  [ -n "$1" ] && [ "$(viewer_state "$1")" = open ] || return 0
  retry cmux close-surface --surface "$1" --workspace "$CMUX_WORKSPACE_ID" >/dev/null
}

focused() {
  retry cmux --json identify | python3 -c 'import json,sys
try: print(json.load(sys.stdin)["focused"]["surface_ref"])
except Exception: pass'
}

# --no-focus isn't honoured when a viewer opens as a tab in an existing pane,
# and cmux moves focus a moment after `cmux diff` returns. So note where focus
# was before opening anything, and put it back once if it lands on our viewer.
restore_focus() {   # restore_focus <surface focused before>
  local before="$1" now i
  [ -n "$before" ] || return 0
  for i in 1 2 3 4; do
    sleep 0.4
    now="$(focused)"
    [ -n "$now" ] && [ "$now" != "$before" ] || continue
    if [ "$now" = "$(ref_of b)" ] || [ "$now" = "$(ref_of t)" ]; then
      retry cmux focus-panel --panel "$before" >/dev/null
      return 0
    fi
  done
}

# ---- tabs (b = Branch diff, t = Claude last turn) ----------------------------

ref_of() { cat "$D/$1.ref" 2>/dev/null; }

tab_wanted() {      # false once you have closed tab $1 yourself
  local tab="$1"
  [ -f "$D/$tab.closed" ] && return 1
  [ -f "$D/$tab.ref" ] || return 0
  case "$(viewer_state "$(ref_of "$tab")")" in
    open) return 0 ;;
    gone) : >"$D/$tab.closed"; rm -f "${D:?}/$tab.ref" ;;
  esac
  return 1          # when cmux can't say, leave the tab alone this time
}

replace_tab() {     # replace_tab <tab> <cmux diff args...>: open the new one, then close the old
  local tab="$1" old out ref i
  shift
  old="$(ref_of "$tab")"
  out="$(cd "$root" && retry cmux diff "$@" --no-focus \
          --surface "$CMUX_SURFACE_ID" --workspace "$CMUX_WORKSPACE_ID")" || {
    echo "$(date +%T) open $tab failed: $out"; return 1; }
  ref="$(printf '%s' "$out" | grep -o 'surface=surface:[0-9]*' | head -1 | cut -d= -f2)"
  [ -n "$ref" ] || return 1
  echo "$ref" >"$D/$tab.ref"
  # cmux lists a new viewer only after a moment, and can't close it before that.
  for i in 1 2 3 4 5 6 7 8 9 10; do
    [ "$(viewer_state "$ref")" = open ] && break
    sleep 0.2
  done
  "${0%/*}/../cmux/diff-colors.sh" "$ref"
  # If the session ended meanwhile its folder is gone, so nobody else will close this.
  if [ ! -f "$D/$tab.ref" ]; then close_ref "$ref"; return 1; fi
  close_ref "$old"
  return 0
}

# ---- git ---------------------------------------------------------------------

branch_hash() {     # changes when commits, tracked files or the base branch change
  local head diff
  head="$(repo_git rev-parse --verify -q HEAD)" || return 1
  diff="$(set -o pipefail; repo_git diff HEAD --no-ext-diff | shasum)" || return 1
  echo "$head $diff $(repo_git rev-parse --verify -q origin/HEAD) $(repo_git rev-parse --verify -q main)" |
    shasum | cut -c1-40
}

private_git() {     # git with new objects written to $D/objects instead of the repo
  local alt
  alt="$(repo_git rev-parse --path-format=absolute --git-path objects)" || return 1
  case "$alt" in *[:\"\\]*) alt="\"$(printf '%s' "$alt" | sed 's/[\"\\]/\\&/g')\"" ;; esac
  GIT_OBJECT_DIRECTORY="$D/objects" GIT_ALTERNATE_OBJECT_DIRECTORIES="$alt" repo_git "$@"
}

snapshot() (        # print a git tree id for the work tree, untracked files included
  set -o pipefail   # a failed scan must not look like deleted files
  idx="${D:?}/index.$$"
  real="$(repo_git rev-parse --path-format=absolute --git-path index)" || exit 1
  # Start from git's index so only changed files are re-read. A new repo has none.
  [ ! -f "$real" ] || cp "$real" "$idx" || exit 1
  trap 'rm -f "${D:?}/index.$$" "${D:?}/index.$$.lock"' EXIT
  export GIT_INDEX_FILE="$idx"
  private_git add -u || exit 1
  repo_git ls-files -o --exclude-standard -z |
    python3 -c 'import os,sys
root, limit, left = os.fsencode(sys.argv[1]), int(sys.argv[2]), int(sys.argv[3])
keep = []
for f in sys.stdin.buffer.read().split(b"\0"):
    if not f or f.endswith(b"/"): continue    # "/" = another git repo inside this one
    try: size = os.lstat(os.path.join(root, f)).st_size
    except (FileNotFoundError, NotADirectoryError): continue
    if size > limit: continue
    left -= size
    if left < 0: sys.exit("too many untracked files to snapshot")
    keep.append(f + b"\0")
sys.stdout.buffer.write(b"".join(keep))' "$root" "$MAX_FILE" "$MAX_TOTAL" |
    private_git update-index --add --remove -z --stdin || exit 1
  private_git write-tree
)

load() {            # read this session's repo; fails if the session isn't tracked
  root="$(cat "$D/repo" 2>/dev/null)" && [ -n "$root" ]
}

# ---- sessions ----------------------------------------------------------------

background() {      # run this script again, detached, as: <mode> <session folder>
  "$0" "$@" >>"$STATE/log" 2>&1 </dev/null &
  disown
}

lock() {            # one viewer job at a time per session; fails once the session ended
  local n=0 holder
  until ln -s "$$" "$D/lock" 2>/dev/null; do    # the link's target is the holder's pid
    [ -d "$D" ] || return 1
    holder="$(readlink "$D/lock")"
    if [ -n "$holder" ] && ! kill -0 "$holder" 2>/dev/null; then rm -f "${D:?}/lock"; continue; fi
    n=$((n + 1)); [ "$n" -lt 150 ] || return 1  # 30 s: leave it to the next turn
    sleep 0.2
  done
  trap '[ "$(readlink "$D/lock")" = "$$" ] && rm -f "${D:?}/lock"' EXIT
}

is_session() {      # is $1 really one of our session folders?
  [ -d "$1" ] && [ ! -L "$1" ] && [ -f "$1/repo" ] && [ -f "$1/workspace" ] || return 1
  printf '%s\n' "${1##*/}" | grep -Eq '^[A-Za-z0-9-]+_[0-9]+_[A-Za-z0-9]{6}$'
}

retire() {          # end session folder $1: later jobs see it gone, its viewers get closed
  local dead="$STATE/ended.${1##*/}"
  is_session "$1" && mv "$1" "$dead" 2>/dev/null && background _close "$dead"
}

retire_old_files() { # the first version of this script kept loose files per terminal
  local old="$STATE/$CMUX_SURFACE_ID" dead f
  [ -f "$old.repo" ] || return 0
  dead="$(mktemp -d "$STATE/ended.${CMUX_SURFACE_ID}_0_XXXXXX")" || return 0
  for f in repo log b.ref b.hash b.closed t.ref t.base t.patch t.closed; do
    [ -f "$old.$f" ] && mv "$old.$f" "$dead/$f"
  done
  echo "$CMUX_WORKSPACE_ID" >"$dead/workspace"
  background _close "$dead"
}

begin() {           # start tracking the repo that contains folder $1
  local d pid me
  me="$(claude_pid)"
  for d in "$STATE"/*_*_*; do
    is_session "$d" || continue
    pid="${d%_*}"; pid="${pid##*_}"
    case "$d" in
      "$STATE/$CMUX_SURFACE_ID"_*)
        # Still live, in this terminal: we were started from inside it.
        [ "$pid" = "$me" ] || [ "$pid" = 0 ] || has_ended "$pid" || return 1
        retire "$d" ;;                          # this session resuming, or a crashed one
      *) has_ended "$pid" && retire "$d" ;;     # crashed in another terminal
    esac
  done
  retire_old_files
  root="$(git -C "$1" rev-parse --show-toplevel 2>/dev/null)" || return 1
  D="$(mktemp -d "$STATE/${CMUX_SURFACE_ID}_${me}_XXXXXX")" || return 1
  echo "$CMUX_WORKSPACE_ID" >"$D/workspace"
  echo "$root" >"$D/repo"
  background _open "$D"
}

case "$mode" in
start|turn-start|refresh|stop)
  mkdir -p "$STATE" && chmod 700 "$STATE" || exit 0
  input="$(cat 2>/dev/null || true)"
  field() { printf '%s' "$input" | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get(sys.argv[1], ""))
except Exception: pass' "$1"; }
  D=""
  if [ "$mode" != start ]; then
    for d in "$STATE/${CMUX_SURFACE_ID}_$(claude_pid)"_*; do is_session "$d" && D="$d"; done
  fi
  ;;
_open|_refresh|_close)
  D="${2:-}"; name="${D##*/}"
  [ "$D" = "$STATE/$name" ] && [ -f "$D/workspace" ] && [ ! -L "$D" ] || exit 0
  case "$mode:$name" in _close:ended.*_*_*) ;; _close:*) exit 0 ;; *) is_session "$D" || exit 0 ;; esac
  CMUX_WORKSPACE_ID="$(cat "$D/workspace")"
  ;;
*) exit 0 ;;
esac

case "$mode" in
start)
  cwd="$(field cwd)"
  begin "${cwd:-$PWD}"
  ;;

turn-start)
  # Runs before Claude starts on your message, so it must finish first.
  if [ -z "$D" ] && opted_in && [ -f "$STATE/$CMUX_SURFACE_ID.repo" ]; then
    cwd="$(field cwd)"
    begin "${cwd:-$PWD}"
  fi
  [ -n "$D" ] && load && [ ! -f "$D/t.closed" ] || exit 0
  rm -rf "${D:?}/objects"; rm -f "${D:?}/t.base"
  mkdir "$D/objects" || exit 0
  base="$(snapshot 2>>"$STATE/log")" && echo "$base" >"$D/t.base"
  ;;

refresh)
  [ -n "$D" ] && load || exit 0
  # Work out the turn's diff now, before your next message can start changing files.
  if [ -s "$D/t.base" ]; then
    base="$(cat "$D/t.base")"; rm -f "${D:?}/t.base"
    if now="$(snapshot 2>>"$STATE/log")" &&
       private_git diff --no-ext-diff --no-color "$base" "$now" >"$D/t.new" 2>>"$STATE/log"; then
      mv "$D/t.new" "$D/t.patch" && : >"$D/t.pending"
    fi
  fi
  background _refresh "$D"
  ;;

stop)
  [ "$(field reason)" = "clear" ] && exit 0   # /clear: same terminal carries on
  [ -n "$D" ] && retire "$D"
  ;;

# ---- background jobs ----

_open)
  load && lock || exit 0
  before="$(focused)"
  hash="$(branch_hash)"
  replace_tab b --branch && echo "$hash" >"$D/b.hash"
  restore_focus "$before"
  ;;

_refresh)
  load && lock || exit 0
  before="$(focused)"
  if tab_wanted b; then
    if hash="$(branch_hash)" && [ "$hash" != "$(cat "$D/b.hash" 2>/dev/null)" ]; then
      replace_tab b --branch && echo "$hash" >"$D/b.hash"
    fi
  fi
  if rm "${D:?}/t.pending" 2>/dev/null && tab_wanted t; then
    if [ -s "$D/t.patch" ]; then
      replace_tab t "$D/t.patch" --title "Claude last turn — $(basename "$root")"
    else
      # This turn changed nothing: drop the previous turn's tab.
      close_ref "$(ref_of t)"; rm -f "${D:?}/t.ref"
    fi
  fi
  restore_focus "$before"
  ;;

_close)
  trap '' HUP
  for tab in b t; do close_ref "$(ref_of "$tab")"; done
  rm -rf "${D:?}"
  # Keep the log small.
  [ "$(wc -c <"$STATE/log")" -lt 100000 ] || : >"$STATE/log"
  ;;
esac 2>/dev/null
exit 0
