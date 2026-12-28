echo -n 'Loading zsh profile...'

# load all customizations from ~/.profile.d directory
if [ -d ~/.profile.d ]; then
    for i in ~/.profile.d/*.sh; do
        if [ -r $i ]; then
            echo -n .
            source ${i}
        fi
    done
    unset i
fi

# after profile.d so every fpath addition is picked up
autoload -Uz compinit && compinit

echo 'SONNEK BOOM'


# Added by git-ai installer on Wed Dec 16 11:18:53 2026
export PATH="/Users/ryansonnek/.git-ai/bin:$PATH"

# git-ai shim PATH (BetterUp cross-platform stub)
[[ -d "$HOME/.git-ai/bin" ]] && export PATH="$HOME/.git-ai/bin:$PATH"
