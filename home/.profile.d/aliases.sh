# Easier navigation
alias ..="cd .."
alias p="cd ~/Projects"
alias o="open"
alias oo="open ."

# Command Shortcuts
alias g="git"
alias b="bundle"
alias d="docker"
alias dc="docker compose"

# Search history (usage: hist <pattern>)
hist() { history | grep "$1"; }
alias h="history"

# Get OS X Software Updates, and update installed Ruby gems, Homebrew, npm, and their installed packages
alias update='sudo softwareupdate -i -a; brew update; brew upgrade; npm update npm -g; npm update -g'

# Ring the terminal bell (useful when executing time-consuming commands)
alias badge="tput bel"

# Flush Directory Service cache
alias flush="dscacheutil -flushcache && killall -HUP mDNSResponder"

# PlistBuddy alias, because sometimes `defaults` just doesn’t cut it
alias plistbuddy="/usr/libexec/PlistBuddy"

# Print today's ISO-8601 date and copy it to clipboard
today() {
  local d="$(date "+%Y-%m-%d")"
  echo -n "$d" | pbcopy
  echo "$d"
}
