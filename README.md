# dotfiles

Shell setup for the Mac (cmux / Ghostty, zsh).

- `zsh/devtools.zsh`: zoxide, fzf, eza aliases, mise, direnv, Starship, autosuggestions, syntax highlighting. Colours avoid red vs green. Aliases and the prompt are skipped in agent shells (Claude Code, Codex).
- `starship.toml`: the prompt.
- `cmux/cmux.json`: cmux settings for every project under `~/Developer`, linked from `~/Developer/.cmux/cmux.json`. Adds a ± "Show changes" button to each pane's toolbar that opens the diff viewer for the branch. It retries because cmux 0.65.2 drops larger socket requests at random.
- `ghostty.config`: a copy of `~/.config/ghostty/config` (cmux reads it too): colour-blind-safe palette, black background, split keys. After changing the live file, copy it back here: `cp ~/.config/ghostty/config ~/Developer/dotfiles/ghostty.config`.

## Install on a new Mac

```sh
brew install zoxide fzf ripgrep fd eza bat mise direnv starship zsh-autosuggestions zsh-syntax-highlighting
git clone git@github.com:chrismalasics/dotfiles.git ~/Developer/dotfiles
mkdir -p ~/.config/ghostty && cp ~/Developer/dotfiles/ghostty.config ~/.config/ghostty/config
mkdir -p ~/Developer/.cmux && ln -s ~/Developer/dotfiles/cmux/cmux.json ~/Developer/.cmux/cmux.json
echo '[[ -r ~/Developer/dotfiles/zsh/devtools.zsh ]] && source ~/Developer/dotfiles/zsh/devtools.zsh' >> ~/.zshrc
```

No secrets go in this repo: per-project secrets belong in each project's `.envrc` (direnv).
