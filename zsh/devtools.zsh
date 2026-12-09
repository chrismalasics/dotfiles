# Dev quality-of-life tools — loaded from ~/.zshrc (added 2026-12-09).
# Colours avoid red-vs-green; meaning is carried by symbols or style too.

DOTFILES="${DOTFILES:-$HOME/Developer/dotfiles}"
BREW="${HOMEBREW_PREFIX:-/opt/homebrew}"

# Agents (Claude Code sets CLAUDECODE=1; Codex sets CODEX_SANDBOX*) get plain
# tools: no aliases, no fancy prompt, so command output stays predictable.
_is_agent_shell() { [[ -n "$CLAUDECODE" || -n "$CODEX_SANDBOX" || -n "$CODEX_SANDBOX_NETWORK_DISABLED" ]]; }

# --- Always on (useful for agents too) ---------------------------------------
command -v mise   >/dev/null && eval "$(mise activate zsh)"     # per-project tool versions
command -v direnv >/dev/null && eval "$(direnv hook zsh)"       # per-project env vars (.envrc)

[[ -o interactive ]] || return 0
_is_agent_shell && return 0

# --- zoxide: `z foo` jumps to the best-matching folder, `zi` picks from a list
command -v zoxide >/dev/null && eval "$(zoxide init zsh)"

# --- fzf: Ctrl-R history, Ctrl-T files, Alt-C folders (fd for speed) --------
if command -v fzf >/dev/null; then
  export FZF_DEFAULT_COMMAND='fd --type f --hidden --exclude .git'
  export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
  export FZF_ALT_C_COMMAND='fd --type d --hidden --exclude .git'
  export FZF_DEFAULT_OPTS='--height 40% --layout reverse --border'
  source <(fzf --zsh)
fi

# --- eza: nicer ls (cat is left alone; use `bat` explicitly) -----------------
if command -v eza >/dev/null; then
  # git status column: new=cyan, modified=blue, deleted=magenta (letters N/M/D too)
  export EZA_COLORS="ga=36:gm=34:gd=35:gv=33:gt=33"
  alias ls='eza --group-directories-first'
  alias ll='eza -l --git --group-directories-first'
  alias la='eza -la --git --group-directories-first'
  alias lt='eza --tree --level 2 --git-ignore'
fi
export BAT_THEME="${BAT_THEME:-ansi}"

# --- cmux diff viewer shortcuts (only work inside cmux terminals) -----------
# dif = uncommitted, difs = staged, difb = branch vs main. Extra args pass through,
# e.g. `difb --base origin/develop` or `dif --repo ~/Developer/speedcam`.
if [[ -n "$CMUX_SOCKET_PATH" ]] && command -v cmux >/dev/null; then
  dif()  { cmux diff --unstaged --font-size 13 --focus true "$@"; }
  difs() { cmux diff --staged   --font-size 13 --focus true "$@"; }
  difb() { cmux diff --branch   --font-size 13 --focus true "$@"; }
fi

# --- Starship prompt ---------------------------------------------------------
if command -v starship >/dev/null; then
  export STARSHIP_CONFIG="$DOTFILES/starship.toml"
  eval "$(starship init zsh)"
fi

# --- Autocomplete: grey ghost-text suggestions from history (→ to accept) ----
if [[ -r $BREW/share/zsh-autosuggestions/zsh-autosuggestions.zsh ]]; then
  ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=8'
  ZSH_AUTOSUGGEST_STRATEGY=(history completion)
  source $BREW/share/zsh-autosuggestions/zsh-autosuggestions.zsh
fi

# Tab completion: menu you can arrow through, case-insensitive matching
autoload -Uz compinit && compinit -C
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'

# --- Syntax highlighting (must be last). Default is green=ok / red=bad;
# here: known commands blue bold, unknown magenta underlined.
if [[ -r $BREW/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]]; then
  source $BREW/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
  typeset -A ZSH_HIGHLIGHT_STYLES
  ZSH_HIGHLIGHT_STYLES[unknown-token]='fg=magenta,bold,underline'
  ZSH_HIGHLIGHT_STYLES[command]='fg=blue,bold'
  ZSH_HIGHLIGHT_STYLES[builtin]='fg=blue,bold'
  ZSH_HIGHLIGHT_STYLES[alias]='fg=blue,bold'
  ZSH_HIGHLIGHT_STYLES[function]='fg=blue,bold'
  ZSH_HIGHLIGHT_STYLES[precommand]='fg=blue,underline'
  ZSH_HIGHLIGHT_STYLES[path]='underline'
  ZSH_HIGHLIGHT_STYLES[single-quoted-argument]='fg=yellow'
  ZSH_HIGHLIGHT_STYLES[double-quoted-argument]='fg=yellow'
fi
