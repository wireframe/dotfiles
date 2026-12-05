# reload your shell profile
if [[ -n "$ZSH_VERSION" ]]; then
  alias reload='. ~/.zshrc'
elif [[ -n "$BASH_VERSION" ]]; then
  alias reload='. ~/.bash_profile'
fi
