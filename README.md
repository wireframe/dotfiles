# Ryan's macOS dotfiles

Personal dotfiles managed by [Homesick](https://github.com/technicalpickles/homesick).

## What's here

- **Shell config**: zsh (primary) and bash (fallback) via `~/.profile.d/*.sh`
- **Git**: config, aliases, ignore rules, commit message template
- **Editors**: Emacs (doom), vim
- **Tools**: mise (version manager), 1Password CLI, gh, hunk, herdr, claude
- **Scripts**: custom utilities in `home/bin/`

## Structure

```
home/
├── .profile.d/          # shell snippets (loaded by .zshrc/.bash_profile)
├── .config/
│   ├── git/             # git config, ignore, message
│   ├── doom/            # emacs doom config
│   ├── mise/            # mise version manager
│   └── ...
├── .claude/
│   ├── CLAUDE.md        # claude code instructions
│   └── skills/          # custom skills
└── bin/                 # custom scripts
```

## Installation

```bash
gem install homesick
homesick clone ryan.sonnek/dotfiles  # or your fork
homesick symlink dotfiles
```

After symlink, reload your shell:

```bash
source ~/.zshrc
```

## Secrets

Secrets live in `home/.profile.d/secrets.sh` (gitignored) and should reference 1Password CLI:

```bash
export GITHUB_TOKEN=$(op read "op://Private/github-api/token")
```

Never commit tokens. The `.gitignore` uses an allowlist for `home/.claude/` to prevent accidental secret leakage.

## Maintenance

- **Update doom emacs**: `cd ~/.emacs.d && git pull && doom sync`
- **Update mise tools**: `mise upgrade`
- **Reload shell**: `reload` (alias defined in `.profile.d/reload.sh`)

## Notes

- The `.emacs.d/` directory is a git submodule pinned to doomemacs
- Claude runtime state (`plugins/`, `cache/`, etc.) lives outside the repo via `.gitignore` allowlist
- Herdr and hunk configs are tracked; their runtime state is ignored