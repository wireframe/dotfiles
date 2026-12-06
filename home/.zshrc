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
