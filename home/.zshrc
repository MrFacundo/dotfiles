# Fix for something. Expands to nothing a pattern that matches nothing.
setopt null_glob

# ---- Key bindings----
bindkey '^Z' undo

# ---- Oh My Zsh configuration ----
export ZSH="$HOME/.oh-my-zsh"

# ---- Oh My Zsh plugins ----
plugins=(
    fzf
    zsh-autosuggestions
    zsh-syntax-highlighting
    zsh-history-substring-search
    you-should-use
)

source $ZSH/oh-my-zsh.sh

# ---- Custom PATH additions ----
export PATH="$HOME/.rvm/gems/ruby-3.4.1/bin:$HOME/.rvm/bin:$PATH"
export PATH="$PATH:$HOME/.spicetify"
export PATH="$PATH:$HOME/.local/share/gem/ruby/3.0.0/bin"
export PATH="$PATH:$HOME/.gem/bin"
export PATH="$PATH:$HOME/.gem/ruby/3.3.0/bin"
export PATH="$PATH:/usr/bin/code"
export PATH="$PATH:$HOME/.local/bin"
export PATH="$PATH:$HOME/.opencode/bin"
export GEM_PATH="$GEM_HOME"
export PATH="$PATH:$GEM_HOME/bin"
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"
export PATH="$HOME/.local/bin:$PATH"

# ---- NVM (Node Version Manager) ----
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh" --no-use  # This loads nvm, skipping the slow automatic `nvm use`
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion

# Put the default node on PATH directly: highest installed version matching the default alias
if [ -r "$NVM_DIR/alias/default" ]; then
  default_node=("$NVM_DIR"/versions/node/v${$(<"$NVM_DIR/alias/default")#v}*(N/nOn[1]))
  if (( $#default_node )); then
    export PATH="$default_node[1]/bin:$PATH"
  elif (( $+functions[nvm] )); then
    nvm use default --silent
  fi
  unset default_node
fi

# Switch node version on cd when the directory has a .nvmrc, back to the default when it does not
autoload -U add-zsh-hook
load-nvmrc() {
  local nvmrc_path
  nvmrc_path="$(nvm_find_nvmrc)"

  if [ -n "$nvmrc_path" ]; then
    local nvmrc_node_version
    nvmrc_node_version=$(nvm version "$(cat "$nvmrc_path")")

    if [ "$nvmrc_node_version" = "N/A" ]; then
      nvm install
    elif [ "$nvmrc_node_version" != "$(nvm version)" ]; then
      nvm use --silent
    fi
  elif [ -n "$(PWD=$OLDPWD nvm_find_nvmrc)" ] && [ "$(nvm version)" != "$(nvm version default)" ]; then
    nvm use default --silent
  fi

  # Active node version for the starship prompt, set anywhere below a .nvmrc
  if [ -n "$nvmrc_path" ]; then
    export NVMRC_NODE="${$(whence -p node):h:h:t}"
  else
    unset NVMRC_NODE
  fi
}
# Only enable auto-switching when NVM loaded; remove any hook from a previous source.
add-zsh-hook -d chpwd load-nvmrc
if (( $+functions[nvm] && $+functions[nvm_find_nvmrc] )); then
  add-zsh-hook chpwd load-nvmrc
  load-nvmrc
fi

# ---- QT Platform Theme ----
export QT_QPA_PLATFORMTHEME=qt5ct

# ---- FZF configuration ----
show_file_or_dir_preview="if [ -d {} ]; then eza --tree --color=always {} | head -200; else bat -n --color=always --line-range :500 {}; fi"

_fzf_comprun() {
  local command=$1
  shift

  case "$command" in
    cd)           fzf --preview 'eza --tree --color=always {} | head -200' "$@" ;;
    export|unset) fzf --preview "eval 'echo \${}'"         "$@" ;;
    ssh)          fzf --preview 'dig {}'                   "$@" ;;
    *)            fzf --preview "$show_file_or_dir_preview" "$@" ;;
  esac
}

# ---- Editor configuration ----
export EDITOR="nvim"
export VISUAL="nvim"
export MOZ_ENABLE_WAYLAND=1

# ---- cliamp secrets (gitignored, referenced as ${VAR} in config.toml) ----
if [ -f "$HOME/.config/cliamp/.env" ]; then
  set -a
  source "$HOME/.config/cliamp/.env"
  set +a
fi

# ---- Starship prompt configuration ----
eval "$(starship init zsh)"
alias termread="bun run $HOME/Downloads/termread/cli.ts"

# bun completions
[ -s "$HOME/.bun/_bun" ] && source "$HOME/.bun/_bun"


# ---- Zoxide (placed last to avoid complaints) ----
eval "$(zoxide init zsh)"

export PATH=$PATH:$HOME/.spicetify
