echo -n 'Loading bash profile...'

# load all customizations from ~/.profile.d directory
if [ -d ~/.profile.d ]; then
  for i in ~/.profile.d/*.sh; do
    if [ -r $i ]; then
      echo -n .
      source $i
    fi
  done
  unset i
fi

echo 'SONNEK BOOM 🔥🔥🔥'
# Added by git-ai installer on Wed Dec 16 11:18:53 2026
export PATH="/Users/ryansonnek/.git-ai/bin:$PATH"
