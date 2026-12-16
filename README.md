# dotfiles

Shell setup for the Mac (cmux / Ghostty, zsh).

- `zsh/devtools.zsh`: zoxide, fzf, eza aliases, mise, direnv, Starship, autosuggestions, syntax highlighting. Colours avoid red vs green. Aliases and the prompt are skipped in agent shells (Claude Code, Codex).
- `starship.toml`: the prompt.
- `cmux/cmux.json`: cmux settings for every project under `~/Developer`, linked from `~/Developer/.cmux/cmux.json`. Adds a ± "Show changes" button to each pane's toolbar that opens the branch diff as a split, replacing the one from the previous click. The work is in `cmux/show-changes.sh`, which retries because cmux 0.65.2 drops larger socket requests at random.
- `claude/diff-pane-hook.sh`: Claude Code hooks that keep cmux's built-in diff viewer open beside each Claude session started inside a git repo, in two tabs:
  - **Branch diff** opens at session start and is replaced after each Claude turn when the diff changed (cmux's viewer is a snapshot).
  - **Claude last turn** shows only what the latest turn changed, new files included. cmux's own Last turn source doesn't record Claude Code turns (cmux 0.65.2), hence this.

  It snapshots the work tree when you send a message and compares it when Claude finishes. Nothing is staged, committed or written to your repo: snapshots live in `~/.local/state/cmux-diff-pane`, readable only by you, and are deleted when the session ends. They include untracked files that git doesn't ignore, up to 5 MB each and 50 MB in total. The tabs open without taking focus, close at session end, and stay closed for the session if you close them. Skip it for one session with `CMUX_DIFF_PANE=0 claude`.
- `cmux/diff-colors.sh`: recolours an open cmux diff viewer for red-green colour deficiency: deleted lines on red with a striped edge, added lines on a bluish green with a solid edge, near-white text on both. The button and the hooks run it. The colours are in `cmux/diff-colors.js`. Diffs you open with plain `cmux diff` keep cmux's colours.
- `ghostty.config`: a copy of `~/.config/ghostty/config` (cmux reads it too): colour-blind-safe palette, black background, split keys. After changing the live file, copy it back here: `cp ~/.config/ghostty/config ~/Developer/dotfiles/ghostty.config`.

## Install on a new Mac

You need [Homebrew](https://brew.sh) and the Xcode Command Line Tools (`xcode-select --install`, for `git` and `python3`). The terminal parts also need [cmux](https://cmux.com) or [Ghostty](https://ghostty.org), and the diff panes need cmux and [Claude Code](https://code.claude.com/docs).

Clone to `~/Developer/dotfiles`: the cmux button and the hooks use that path.

```sh
brew install zoxide fzf ripgrep fd eza bat mise direnv starship zsh-autosuggestions zsh-syntax-highlighting
git clone https://github.com/chrismalasics/dotfiles.git ~/Developer/dotfiles

# Shell setup. Skips the line if it's already there.
grep -q 'dotfiles/zsh/devtools.zsh' ~/.zshrc 2>/dev/null ||
  echo '[[ -r ~/Developer/dotfiles/zsh/devtools.zsh ]] && source ~/Developer/dotfiles/zsh/devtools.zsh' >> ~/.zshrc

# Ghostty / cmux look. Asks before replacing a config you already have.
mkdir -p ~/.config/ghostty && cp -i ~/Developer/dotfiles/ghostty.config ~/.config/ghostty/config

# cmux button, for projects under ~/Developer.
mkdir -p ~/Developer/.cmux && ln -s ~/Developer/dotfiles/cmux/cmux.json ~/Developer/.cmux/cmux.json
```

Then open a new terminal window.

For the diff panes, add these to `~/.claude/settings.json`. If it already has a `hooks` section, merge them into it. Restart Claude Code afterwards.

```json
{
  "hooks": {
    "SessionStart": [
      {
        "matcher": "startup|resume",
        "hooks": [{ "type": "command", "command": "~/Developer/dotfiles/claude/diff-pane-hook.sh start", "timeout": 10 }]
      }
    ],
    "UserPromptSubmit": [
      { "hooks": [{ "type": "command", "command": "~/Developer/dotfiles/claude/diff-pane-hook.sh turn-start" }] }
    ],
    "Stop": [
      { "hooks": [{ "type": "command", "command": "~/Developer/dotfiles/claude/diff-pane-hook.sh refresh" }] }
    ],
    "SessionEnd": [
      { "hooks": [{ "type": "command", "command": "~/Developer/dotfiles/claude/diff-pane-hook.sh stop" }] }
    ]
  }
}
```

Keep secrets out of this repo. Per-project ones can go in that project's `.envrc` (loaded by direnv), as long as git ignores it: add `.envrc` to the project's `.gitignore`.
