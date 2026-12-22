# dotfiles

Shell setup for the Mac (cmux / Ghostty, zsh).

- `ghostty.config` sets the split keys and the 16 terminal colours on black. cmux reads the same file. After changing the live copy, run `cp ~/.config/ghostty/config ~/Developer/dotfiles/ghostty.config`.
- `zsh/devtools.zsh` sets up zoxide, fzf, eza aliases, bat, mise, direnv, Starship, autosuggestions and syntax highlighting. Aliases and the prompt are skipped in agent shells (Claude Code, Codex).
- `starship.toml` sets the prompt. Git status shows `+` staged, `!` modified, `?` untracked, `✘` deleted and `⇡⇣` ahead or behind.
- `git/delta.gitconfig` uses delta as the Git pager. It keeps the `+` and `-` signs, shows old and new line numbers and underlines changed words. The line and word backgrounds match the cmux diff panes.
- `cmux/cmux.json`: cmux settings for every project under `~/Developer`, linked from `~/Developer/.cmux/cmux.json`. Adds a ± "Show changes" button to each pane's toolbar that opens the branch diff as a split, replacing the one from the previous click. The work is in `cmux/show-changes.sh`, which retries because cmux 0.65.2 drops larger socket requests at random.
- `claude/diff-pane-hook.sh`: Claude Code hooks that can keep cmux's built-in diff viewer open beside a Claude session started inside a git repo. They are off by default, so an agent runs without a diff updating beside it: use the ± button when it has finished. Turn them on for one session with `CMUX_DIFF_PANE=1 claude`. That session gets two tabs:
  - **Branch diff** opens at session start and is replaced after each Claude turn when the diff changed (cmux's viewer is a snapshot).
  - **Claude last turn** shows only what the latest turn changed, new files included. cmux's own Last turn source doesn't record Claude Code turns (cmux 0.65.2), hence this.

  It snapshots the work tree when you send a message and compares it when Claude finishes. Nothing is staged, committed or written to your repo: snapshots live in `~/.local/state/cmux-diff-pane`, readable only by you, and are deleted when the session ends. They include untracked files that git doesn't ignore, up to 5 MB each and 50 MB in total. The tabs open without taking focus, close at session end, and stay closed for the session if you close them.
- `cmux/diff-colors.sh` applies `cmux/diff-colors.js` when the button or hooks open a diff. Deleted lines have a red background and a striped edge, added lines a green background and a solid edge. Both use near-white text and underline changed words. Diffs you open with plain `cmux diff` keep cmux's colours.

## Colours

The palette is tuned for strong green-weak (deutan) vision. Red has little blue in it. Green has plenty and is lighter. The shell tools use the terminal colours. The two diff viewers need darker backgrounds for light text, so keep their four hex colours in sync.

- Git changes use green for new files, blue for modifications and renames, and red for deletions and conflicts. Starship also uses green for the staged `+` and magenta for the branch. eza keeps the Git letters and marks directories with `/` and executables with `*`.
- Paths are cyan and commands are bold blue. In zsh, an existing path is underlined, an unknown command is red and underlined, and yellow flags expansions and redirects. Suggestions and comments are grey. A failed command leaves a red `✗` in the prompt.
- fzf underlines matches. The current row has a cyan background and a `❯`, marked rows a yellow background and a `+`. bat and delta use the `ansi` syntax theme.

To find out what suits your own eyes, open `colour-vision-test.html` in a browser. It takes about 3 to 5 minutes, estimates which colours you find hard to tell apart and how strongly, and suggests what to look for in a palette. It runs offline and saves nothing. It is a screening estimate, not a diagnosis. The palette here was tuned from one such result, so change it if yours differs.

## Install on a new Mac

You need [Homebrew](https://brew.sh) and the Xcode Command Line Tools (`xcode-select --install`, for `git` and `python3`). The terminal parts also need [cmux](https://cmux.com) or [Ghostty](https://ghostty.org), and the diff panes need cmux and [Claude Code](https://code.claude.com/docs).

Clone to `~/Developer/dotfiles`: the cmux button and the hooks use that path.

```sh
brew install zoxide fzf ripgrep fd eza bat git-delta mise direnv starship zsh-autosuggestions zsh-syntax-highlighting
git clone https://github.com/chrismalasics/dotfiles.git ~/Developer/dotfiles

# Include the Git pager settings once.
git config --global --add include.path ~/Developer/dotfiles/git/delta.gitconfig

# Shell setup. Skips the line if it's already there.
grep -q 'dotfiles/zsh/devtools.zsh' ~/.zshrc 2>/dev/null ||
  echo '[[ -r ~/Developer/dotfiles/zsh/devtools.zsh ]] && source ~/Developer/dotfiles/zsh/devtools.zsh' >> ~/.zshrc

# Ghostty / cmux look. Asks before replacing a config you already have.
mkdir -p ~/.config/ghostty && cp -i ~/Developer/dotfiles/ghostty.config ~/.config/ghostty/config

# cmux button, for projects under ~/Developer.
mkdir -p ~/Developer/.cmux && ln -s ~/Developer/dotfiles/cmux/cmux.json ~/Developer/.cmux/cmux.json
```

Then open a new terminal window.

For the optional diff panes, add these to `~/.claude/settings.json`. If it already has a `hooks` section, merge them into it. Restart Claude Code afterwards.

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

## Agents in the cmux right sidebar

Generate the private index, then select the native panel.

```sh
"$HOME/Developer/dotfiles/cmux/agent_panel.py" --refresh
cmux right-sidebar set custom agents
```

The panel follows the selected workspace and its focused folder. Click Markdown for a formatted split or another file for a preview. Right-click a row to copy its path. Claude and Codex have separate views.

The book button in each pane's toolbar (`cmux/show-agents.sh`) refreshes the list and shows the panel. Or run the generator again when files change. cmux hot-reloads `~/.config/cmux/sidebars/agents.js`. The file is private (0600) and contains labels and paths. The sidebar API has no background shell action. For a Claude command hook, use `"$HOME/Developer/dotfiles/cmux/agent_panel.py"` with no arguments. It runs quietly and exits successfully even if a refresh fails. Use `--refresh` to see errors.

To add an agent, put one Python file in `cmux/agents/` with `NAME`, `SECTIONS` and `items(panel)`. Use `panel.file(section, path, label)` to add readable files. A call with no folder collects personal files once. Optional `INDEX_FILES` names identify subfolders with their own instructions.

Run `python3 cmux/test-agents-sidebar.py` for the offline fixture and JavaScript checks.
