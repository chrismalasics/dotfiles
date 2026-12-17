# Dev quality-of-life tools — loaded from ~/.zshrc (added 2026-12-09).
# ANSI colours come from ghostty.config. Keep the symbols and styles too.

DOTFILES="${DOTFILES:-$HOME/Developer/dotfiles}"
BREW="${HOMEBREW_PREFIX:-$(brew --prefix 2>/dev/null || echo /opt/homebrew)}"

# Agents (Claude Code sets CLAUDECODE=1; Codex sets CODEX_SANDBOX*) get plain
# tools: no aliases, no fancy prompt, so command output stays predictable.
_is_agent_shell() { [[ -n "${CLAUDECODE:-}${CODEX_SANDBOX:-}${CODEX_SANDBOX_NETWORK_DISABLED:-}" ]]; }

# --- Always on (useful for agents too) ---------------------------------------
command -v mise   >/dev/null && eval "$(mise activate zsh)"     # per-project tool versions
command -v direnv >/dev/null && eval "$(direnv hook zsh)"       # per-project env vars (.envrc)

[[ -o interactive ]] || return 0
_is_agent_shell && return 0

# --- Tab completion (before zoxide, which adds its own): menu you can arrow through, case-insensitive matching
autoload -Uz compinit && compinit -C
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'

# --- zoxide: `z foo` jumps to the best-matching folder, `zi` picks from a list
command -v zoxide >/dev/null && eval "$(zoxide init zsh)"

# --- fzf: Ctrl-R history, Ctrl-T files, Alt-C folders (fd for speed) --------
if command -v fzf >/dev/null; then
  export FZF_DEFAULT_COMMAND='fd --type f --hidden --exclude .git'
  export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
  export FZF_ALT_C_COMMAND='fd --type d --hidden --exclude .git'
  export FZF_DEFAULT_OPTS='--height 40% --layout reverse --border'
  # Black on bright cyan for the current row, black on yellow for marked rows.
  # Underline matches even when the row background changes.
  FZF_DEFAULT_OPTS+=' --color=base16,fg:7,bg:0,hl:3:bold:underline,fg+:0:bold,bg+:14,hl+:0:bold:underline'
  FZF_DEFAULT_OPTS+=' --color=selected-fg:0,selected-bg:3,selected-hl:0:bold:underline,gutter:0,pointer:0:bold,marker:0:bold'
  FZF_DEFAULT_OPTS+=' --pointer=❯ --marker=+'
  FZF_DEFAULT_OPTS+=' --color=prompt:4:bold,query:15,info:7,border:8,spinner:6,header:6'
  source <(fzf --zsh)
fi

# --- eza: nicer ls (cat is left alone; use `bat` explicitly) -----------------
if command -v eza >/dev/null; then
  # Start without extension colours. Keep type indicators (/, *, @) in the terminal.
  export EZA_COLORS="reset:di=1;36:ln=4;36:lp=36:ex=1;34:or=1;4;31:bO=4;31:pi=33:so=35:bd=33:cd=33"
  # Permissions, size and date.
  EZA_COLORS+=":ur=37:gr=37:tr=37:uw=33:gw=33:tw=33:ux=1;34:ue=1;34:gx=1;34:tx=1;34:su=1;4;33:sf=1;4;33"
  EZA_COLORS+=":sn=37:sb=1;37:da=37:uu=37:gu=37:xx=90"
  # Git letters: new (including untracked), modified, deleted, renamed, type, ignored, conflict.
  EZA_COLORS+=":ga=32:gm=34:gd=31:gv=34:gt=34:gi=90:gc=1;4;31"
  alias ls='eza --classify=auto --group-directories-first'
  alias ll='eza -l --git --classify=auto --group-directories-first'
  alias la='eza -la --git --classify=auto --group-directories-first'
  alias lt='eza --tree --level 2 --git-ignore --classify=auto'
fi
# bat's ansi theme follows the same 16 slots, including in a pager.
export BAT_THEME="${BAT_THEME:-ansi}"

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

# --- Syntax highlighting (must be last) ------------------------------------
if [[ -r $BREW/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]]; then
  source $BREW/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
  typeset -A ZSH_HIGHLIGHT_STYLES
  # Commands, builtins, functions and ordinary aliases fall back to arg0.
  ZSH_HIGHLIGHT_STYLES[arg0]='fg=blue,bold'
  ZSH_HIGHLIGHT_STYLES[suffix-alias]='fg=blue,bold'
  ZSH_HIGHLIGHT_STYLES[global-alias]='fg=blue,bold'
  ZSH_HIGHLIGHT_STYLES[precommand]='fg=blue,bold'
  ZSH_HIGHLIGHT_STYLES[unknown-token]='fg=red,bold,underline'
  ZSH_HIGHLIGHT_STYLES[reserved-word]='fg=magenta,bold'
  ZSH_HIGHLIGHT_STYLES[autodirectory]='fg=cyan,underline'
  ZSH_HIGHLIGHT_STYLES[path]='fg=cyan,underline'
  ZSH_HIGHLIGHT_STYLES[path_prefix]='fg=cyan,bold'
  ZSH_HIGHLIGHT_STYLES[single-hyphen-option]='fg=white,bold'
  ZSH_HIGHLIGHT_STYLES[double-hyphen-option]='fg=white,bold'
  ZSH_HIGHLIGHT_STYLES[single-quoted-argument]='fg=green'
  ZSH_HIGHLIGHT_STYLES[double-quoted-argument]='fg=green'
  ZSH_HIGHLIGHT_STYLES[dollar-quoted-argument]='fg=green'
  ZSH_HIGHLIGHT_STYLES[globbing]='fg=yellow,bold'
  ZSH_HIGHLIGHT_STYLES[history-expansion]='fg=yellow,bold'
  ZSH_HIGHLIGHT_STYLES[redirection]='fg=yellow,bold'
  ZSH_HIGHLIGHT_STYLES[comment]='fg=8'
fi
