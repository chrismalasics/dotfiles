# dotfiles

Shell setup for the Mac (cmux / Ghostty, zsh).

- `zsh/devtools.zsh`: zoxide, fzf, eza aliases, mise, direnv, Starship, autosuggestions, syntax highlighting. Colours avoid red vs green. Aliases and the prompt are skipped in agent shells (Claude Code, Codex).
- `starship.toml`: the prompt.

## Install on a new Mac

```sh
brew install zoxide fzf ripgrep fd eza bat mise direnv starship zsh-autosuggestions zsh-syntax-highlighting
git clone git@github.com:chrismalasics/dotfiles.git ~/Developer/dotfiles
echo '[[ -r ~/Developer/dotfiles/zsh/devtools.zsh ]] && source ~/Developer/dotfiles/zsh/devtools.zsh' >> ~/.zshrc
```

No secrets go in this repo: per-project secrets belong in each project's `.envrc` (direnv).
