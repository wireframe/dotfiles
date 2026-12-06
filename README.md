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

Don't export secrets from the shell profile: every process you start would inherit them. Keep each secret in the project's own gitignored env file (mode `600`), and load it only inside that project with a gitignored `mise.local.toml`. The BetterUp 1Password account (`Employee` vault) holds the record of each secret; copy it into the file only when setting up or rotating.

For `betterup-monolith`, the GitHub Packages token lives in `.env.frontend.local`, where the repo's tooling already expects it:

```toml
# betterup-monolith/mise.local.toml
[env]
_.file = ".env.frontend.local"
BUNDLE_RUBYGEMS__PKG__GITHUB__COM = "{{ env.NODE_AUTH_TOKEN }}"
```

Don't call `op read` from `mise.local.toml`. 1Password approves the CLI per terminal session, so every agent shell, editor shim and `mise exec` asks for Touch ID again. A 1Password Environment mounted as a local `.env` file avoids the prompts, but it is a named pipe: processes that read it at the same moment take each other's copies and some get an empty file.

GitHub Packages tokens must be classic PATs with only `read:packages` and an expiry ([create one](https://github.com/settings/tokens/new?scopes=read:packages&description=betterup-packages-mac), then **Configure SSO → Authorize** for `betterup`).

Never commit tokens. The `.gitignore` uses an allowlist for `home/.claude/` to prevent accidental secret leakage.

## Maintenance

- **Update doom emacs**: `doom upgrade`
- **Update mise tools**: `mise upgrade`
- **Reload shell**: `reload` (alias defined in `.profile.d/reload.sh`)

## Notes

- Doom Emacs itself is not tracked here: `~/.emacs.d` is a plain clone of doomemacs, and Doom pins its packages during `doom sync`
- `~/.claude` is symlinked into this repo, so Claude runtime state (`settings.json`, `plugins/`, `cache/`, etc.) lives in the working tree; the `.gitignore` allowlist keeps it untracked. Never `git add -f` under `home/.claude/`
- Herdr and hunk configs are tracked; their runtime state is ignored
