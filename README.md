# dotfiles

Shell setup for the Mac (cmux / Ghostty, zsh).

- `zsh/devtools.zsh`: zoxide, fzf, eza aliases, mise, direnv, Starship, autosuggestions, syntax highlighting. Colours avoid red vs green. Aliases and the prompt are skipped in agent shells (Claude Code, Codex).
- `starship.toml`: the prompt.
- `cmux/cmux.json`: cmux settings for every project under `~/Developer`, linked from `~/Developer/.cmux/cmux.json`. Adds a ± "Show changes" button to each pane's toolbar that opens the branch diff as a split, replacing any diff pane already open. The work is in `cmux/show-changes.sh`, which retries because cmux 0.65.2 drops larger socket requests at random.
- `claude/diff-pane-hook.sh`: Claude Code hooks that keep cmux's built-in diff viewer open beside each Claude session started inside a git repo, in two tabs. **Branch diff** opens at session start and is replaced after each Claude turn when the diff changed (cmux's viewer is a snapshot). **Claude last turn** shows only what the latest turn changed, new files included: the repo is snapshotted into a throwaway git index when you send a message (nothing is staged or committed; about 0.1 s on a 1,000-file repo) and diffed when Claude finishes. cmux's own Last turn source doesn't record Claude Code turns (cmux 0.65.2), hence this. Viewers open without taking focus, close at session end, and stay closed for the session if you close them. Wired up in `~/.claude/settings.json` under `hooks.SessionStart` (matcher `startup|resume`), `UserPromptSubmit`, `Stop` and `SessionEnd`. Skip it for one session with `CMUX_DIFF_PANE=0 claude`.
- `ghostty.config`: a copy of `~/.config/ghostty/config` (cmux reads it too): colour-blind-safe palette, black background, split keys. After changing the live file, copy it back here: `cp ~/.config/ghostty/config ~/Developer/dotfiles/ghostty.config`.

## Install on a new Mac

```sh
brew install zoxide fzf ripgrep fd eza bat mise direnv starship zsh-autosuggestions zsh-syntax-highlighting
git clone git@github.com:chrismalasics/dotfiles.git ~/Developer/dotfiles
mkdir -p ~/.config/ghostty && cp ~/Developer/dotfiles/ghostty.config ~/.config/ghostty/config
mkdir -p ~/Developer/.cmux && ln -s ~/Developer/dotfiles/cmux/cmux.json ~/Developer/.cmux/cmux.json
# then add the four diff-pane hooks above to ~/.claude/settings.json
echo '[[ -r ~/Developer/dotfiles/zsh/devtools.zsh ]] && source ~/Developer/dotfiles/zsh/devtools.zsh' >> ~/.zshrc
```

No secrets go in this repo: per-project secrets belong in each project's `.envrc` (direnv).
