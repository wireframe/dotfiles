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
homesick clone wireframe/dotfiles  # or your fork
homesick symlink dotfiles
```

After symlink, reload your shell:

```bash
source ~/.zshrc
```

Then install Doom Emacs. It lives outside this repo; only the personal config in `~/.config/doom` is tracked:

```bash
git clone --depth 1 https://github.com/doomemacs/doomemacs ~/.emacs.d
~/.emacs.d/bin/doom install
```

## Secrets

Don't export secrets from the shell profile: every process you start would inherit them. Store them in the BetterUp 1Password account (`Employee` vault) and load each one only in the project that needs it, with a gitignored `mise.local.toml` in that project:

```toml
[env]
NODE_AUTH_TOKEN = "{{ exec(command='op read --account betterup.1password.com \"op://Employee/GitHub packages - Mac/credential\"') }}"
BUNDLE_RUBYGEMS__PKG__GITHUB__COM = "{{ env.NODE_AUTH_TOKEN }}"
```

mise calls `op` when you `cd` into the project, not on every prompt, and unsets the variables when you leave. GitHub Packages tokens must be classic PATs with only `read:packages` and an expiry ([create one](https://github.com/settings/tokens/new?scopes=read:packages&description=betterup-packages-mac), then **Configure SSO → Authorize** for `betterup`).

Never commit tokens. The `.gitignore` uses an allowlist for `home/.claude/` to prevent accidental secret leakage.

## Maintenance

- **Update doom emacs**: `doom upgrade`
- **Update mise tools**: `mise upgrade`
- **Reload shell**: `reload` (alias defined in `.profile.d/reload.sh`)

## Notes

- Doom Emacs itself is not tracked here: `~/.emacs.d` is a plain clone of doomemacs, and Doom pins its packages during `doom sync`
- `~/.claude` is symlinked into this repo, so Claude runtime state (`settings.json`, `plugins/`, `cache/`, etc.) lives in the working tree; the `.gitignore` allowlist keeps it untracked. Never `git add -f` under `home/.claude/`
- Herdr and hunk configs are tracked; their runtime state is ignored
