# Activate mise version manager
#
# `mise activate` switches tool versions from a prompt hook, which only runs in
# interactive shells. Apps that copy this shell's PATH at launch (agent
# harnesses, editors) run commands without that hook, so they also need the
# shims, which pick each project's pinned version at run time. The shims go on
# after `mise activate`, because activation moves an existing shims entry to
# the end of PATH, behind the system tools.
if [[ -n "$ZSH_VERSION" ]]; then
  eval "$(mise activate zsh)"
  eval "$(mise activate zsh --shims)"
elif [[ -n "$BASH_VERSION" ]]; then
  eval "$(mise activate bash)"
  eval "$(mise activate bash --shims)"
fi
