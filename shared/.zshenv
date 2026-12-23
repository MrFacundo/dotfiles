typeset -U path PATH

export BUN_INSTALL="$HOME/.bun"
export NVM_DIR="$HOME/.nvm"

path=(
  "$HOME/.local/bin"
  "$BUN_INSTALL/bin"
  "$HOME/.rvm/gems/ruby-3.4.1/bin"
  "$HOME/.rvm/bin"
  $path
  "$HOME/.spicetify"
  "$HOME/.local/share/gem/ruby/3.0.0/bin"
  "$HOME/.gem/bin"
  "$HOME/.gem/ruby/3.3.0/bin"
  "$HOME/.opencode/bin"
)

[[ -f "$HOME/.cargo/env" ]] && source "$HOME/.cargo/env"

export EDITOR="nvim"
export VISUAL="nvim"
export MOZ_ENABLE_WAYLAND=1
export BROWSER="firefox"
