# ~/.zshrc
# Placeholder — add zsh configuration here as needed.
# This file is managed by ~/dotfiles and symlinked to ~/.zshrc.
#
# Fastfetch Rotation
if [[ $- == *i* && -z "$FASTFETCH_SHOWN" && -x ~/.config/fastfetch/rotate.sh ]]; then
  export FASTFETCH_SHOWN=1
  ~/.config/fastfetch/rotate.sh
fi

export PATH="$HOME/.local/bin:$PATH"
