# Activate mise version manager
if [[ -n "$ZSH_VERSION" ]]; then
  eval "$(mise activate zsh)"
elif [[ -n "$BASH_VERSION" ]]; then
  eval "$(mise activate bash)"
fi