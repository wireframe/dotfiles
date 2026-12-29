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

## Local projects

`dev` starts and stops my local projects, and `dev-routes` serves them at `https://<name>.localhost` with no port. [process-compose](https://github.com/F1bonacc1/process-compose) runs the projects.

| Command | What it does |
| --- | --- |
| `dev` | Open the project list, to start, stop and read logs from there |
| `dev ls` | Print the list, running or not |
| `dev start <name>` | Start a project and wait until it is ready |
| `dev stop <name>`, `dev restart <name>` | Stop it, or stop and start it |
| `dev logs <name>` | Print its output; add `-f` to follow |
| `dev reload` | Pick up catalog edits and update the routes |
| `dev up`, `dev down` | Start the runner with the daily projects and the names, or stop it and every project |
| `dev-routes` | Put the `https://` names back after the proxy's config is regenerated |
| `dev-routes --check` | Report projects that share a port or a name |
| `dev-routes --remove` | Take every name out of the proxy |

### Add a project

1. Make its dev server listen on `127.0.0.1` at a fixed port. The proxy can't reach a server that listens only on `::1`, which is Vite's default, and the page returns a 503. For Vite, pass `--host 127.0.0.1 --port <port> --strictPort`.
2. Add it to `~/.config/process-compose/projects.yaml`:

   ```yaml
   example:
     description: What it is
     namespace: personal                      # its group in the list: personal, work or system
     working_dir: "${HOME}/Projects/example"
     command: "exec npm run dev"
     ready_log_line: "ready in"               # text it prints once it is up; dev start waits for it
     x-route: { name: example, port: 5180 }   # https://example.localhost
     disabled: true                           # wait for dev start
     shutdown: { signal: 15, timeout_seconds: 10 }
   ```

3. Run `dev reload`, then `dev start example`. If another project already has its port or name, `dev reload` says so and leaves the names as they were. List any other ports the project uses under `x-ports`, and ports to keep clear of under `x-reserved-ports` at the top of the file, so those are checked too.

A project gets its settings from its own `.env` and its Node version from mise. It doesn't see variables exported in the shell, apart from basics such as `HOME` and `PATH`, so put anything it needs in its `.env`.

### Private settings

This repo is public. Confidential projects, and the name of the proxy container (`x-proxy-container`), go in `~/.config/process-compose/projects.local.yaml`. It has the same format as `projects.yaml` and is merged over it. Git ignores it and nothing backs it up, so copy it by hand to a new laptop.

### How the names work

Another project's Envoy container already owns port 443, so `dev-routes` adds a route for each name to that container's config. The names work only while that container is running. When its own tooling regenerates the config the names disappear, and running `dev-routes` again restores them.

Things to know:

- **Use `https://` links.** The proxy redirects `http://<name>.localhost/some/page` to the home page.
- **Keep Docker's port binding on localhost.** By default Docker publishes port 443 on every network interface, so other devices could open these projects, and most have no login. Set port binding to localhost only in Docker Desktop's network settings, then recreate the proxy container, because the setting applies only to new containers.
- **The certificates and keys** are in `~/.local/share/dev-routes`, outside this repo. `dev-routes` renews them.

### On a new laptop

`mise install` installs process-compose and mkcert. Run `mkcert -install` once so browsers trust the certificates, and restart Firefox if it is open (an error about Firefox databases is harmless), then create `projects.local.yaml`. Set Docker's port binding to localhost, as above.

To start the projects at login, open System Settings, General, Login Items, press **+** under "Open at Login" and choose `~/bin/dev-login.command`. Terminal opens at each login to run it, and its window is safe to close: the runner doesn't depend on it. The `https://` names also need Docker, so turn on "Start Docker Desktop when you sign in" as well. Projects without `disabled: true` start; the rest wait for `dev start`.

Tests: `/usr/bin/ruby test/dev_test.rb` and `/usr/bin/ruby test/dev_routes_test.rb`.

## Maintenance

- **Update doom emacs**: `doom upgrade`
- **Update mise tools**: `mise upgrade`
- **Reload shell**: `reload` (alias defined in `.profile.d/reload.sh`)

## Notes

- Doom Emacs itself is not tracked here: `~/.emacs.d` is a plain clone of doomemacs, and Doom pins its packages during `doom sync`
- `~/.claude` is symlinked into this repo, so Claude runtime state (`settings.json`, `plugins/`, `cache/`, etc.) lives in the working tree; the `.gitignore` allowlist keeps it untracked. Never `git add -f` under `home/.claude/`
- Herdr and hunk configs are tracked; their runtime state is ignored
