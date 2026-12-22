;;; $DOOMDIR/config.el -*- lexical-binding: t; -*-

(setq user-full-name "Ryan Sonnek"
      user-mail-address "ryan@betterup.co")

;; The family must be explicit: the launchd daemon starts with no GUI frame, so a
;; size-only spec gets matched against every installed font and lands on a
;; proportional one (AppleMyungjo), which skews the dashboard banner.
(setq doom-font (font-spec :family "Menlo" :size 16))

(setq doom-theme 'doom-one)

(setq display-line-numbers-type t)

(setq confirm-kill-emacs nil)

;; Doom remaps `delete-frame' to a version that asks "Close frame?". Under the
;; daemon its hidden initial frame always counts as a second frame, so every
;; s-q (bound to `delete-frame' when `daemonp') would prompt.
(global-set-key [remap delete-frame] nil)

(save-place-mode 1)

(setq scroll-margin 3)

(setq evil-want-fine-undo t
      evil-split-window-below t
      evil-vsplit-window-right t)

;; Note: this shadows C-h (help prefix) while in normal mode — use SPC h instead.
(map! :n "C-h" #'evil-window-left
      :n "C-j" #'evil-window-down
      :n "C-k" #'evil-window-up
      :n "C-l" #'evil-window-right)

;; Lock files break tools that watch the filesystem (Next.js HMR,
;; webpack/broccoli livereload, etc.) by creating phantom symlinks.
(setq create-lockfiles nil)

;; Emacs captures Cmd-H / Cmd-Opt-H by default; rebind hide-emacs and
;; hide-others via the Hyper key.
(when (featurep :system 'macos)
  (map! "H-M-h" #'ns-do-hide-others
        "H-h"   #'ns-do-hide-emacs))

(after! ruby-mode
  (setq ruby-insert-encoding-magic-comment nil))

;; The `alien` indexing method shells out to `git ls-files` (already fast and
;; always current), so the cache only adds staleness — new/renamed/deleted files
;; would otherwise require manual `projectile-invalidate-cache' (SPC p i).
(after! projectile
  (setq projectile-enable-caching nil))

;; .env* files are gitignored, so the git/fd indexer never lists them -- yet
;; they're exactly the files you want to jump to from project search.
(defun +projectile-ignored-env-files (root)
  "Gitignored .env* files anywhere under ROOT, relative to ROOT."
  (let ((default-directory root))
    (seq-remove #'directory-name-p
                (split-string (+projectile--git-ignored-env-output) "\0" t))))

(defun +projectile--git-ignored-env-output ()
  (with-output-to-string
    (process-file "git" nil standard-output nil "ls-files" "-z" "--others"
                  "--ignored" "--exclude-standard" "--" ":(glob)**/.env*")))

(defadvice! +projectile-include-ignored-env-files-a (fn root)
  "Add ROOT's gitignored .env* files to its project files."
  :around #'projectile-project-files
  (let ((files (funcall fn root)))
    (if (eq (projectile-project-vcs root) 'git)
        (append files (seq-difference (+projectile-ignored-env-files root) files))
      files)))

(load! "+markdown-preview")

;; nix-darwin's /etc/zshenv unconditionally overwrites PATH when
;; __NIX_DARWIN_SET_ENVIRONMENT_DONE is unset. A launchd-started daemon has it
;; unset, so every `zsh -c' subprocess lost /opt/homebrew/bin -- projectile's
;; `fd' indexing then failed with exit 127. Emacs already has the right PATH via
;; `doom env'; this tells zsh not to replace it.
(setenv "__NIX_DARWIN_SET_ENVIRONMENT_DONE" "1")

;; Emacs runs as a normal GUI app, not a launchd daemon: the Dock, `open -a
;; Emacs' and bb's "Open in Emacs" all reach a daemon that has no window to
;; show. Start the server here so emacsclient (bb's Emacs plugin) still works.
(require 'server)
(unless (server-running-p)
  (server-start))
