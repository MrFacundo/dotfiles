mkcd(){ NAME=$1; mkdir -p "$NAME"; cd "$NAME"; }

listapps() {
  {
    echo "Flatpak installed apps:"
    flatpak list

    echo -e "\nPacman installed packages:"
    pacman -Qe

    echo -e "\nYay (AUR) installed packages:"
    yay -Qm

  } > installed_apps.txt
}

extract () {
  if [ -f $1 ] ; then
    case $1 in
      *.tar.bz2)   tar xjf $1     ;;
      *.tar.gz)    tar xzf $1     ;;
      *.bz2)       bunzip2 $1     ;;
      *.rar)       unrar e $1     ;;
      *.gz)        gunzip $1      ;;
      *.tar)       tar xf $1      ;;
      *.tbz2)      tar xjf $1     ;;
      *.tgz)       tar xzf $1     ;;
      *.zip)       unzip $1       ;;
      *.Z)         uncompress $1  ;;
      *.7z)        7z x $1        ;;
      *)     echo "'$1' cannot be extracted via extract()" ;;
        esac
    else
      echo "'$1' is not a valid file"
    fi
}

ghb() {
  if [ -d .git ] || git rev-parse --git-dir > /dev/null 2>&1; then
    xdg-open $(git remote get-url origin | sed -e's/:/\//' -e's/git@/https:\/\//' -e's/.git$//')
  else
    echo "Not a git repository"
  fi
}

y() {
	local tmp="$(mktemp -t "yazi-cwd.XXXXXX")" cwd
	yazi "$@" --cwd-file="$tmp"z
	IFS= read -r -d '' cwd < "$tmp"
	[ -n "$cwd" ] && [ "$cwd" != "$PWD" ] && builtin cd -- "$cwd"
	rm -f -- "$tmp"
}

linkdot() {
    local src="${2:a}" dots="$HOME/dotfiles"
    local dest="$dots/$1/${src#$HOME/}"
    if [[ $1 != (kde|hypr|shared) || ! -f $src || -L $src || -e $dest ||
        $src != $HOME/* || $src == $dots/* ]]; then
        echo "usage: linkdot <kde|hypr|shared> <file>  (regular file under ~, not yet in the repo)" >&2
        return 1
    fi
    mkdir -p "${dest:h}" && mv "$src" "$dest" && ln -sr "$dest" "$src"
}

dotsync() {
    local dots="$HOME/dotfiles" pkg pkgs=("$@")
    (( $#pkgs )) || pkgs=(shared hypr)
    git -C "$dots" pull --ff-only || return 1
    for pkg in $pkgs; do
        (cd "$dots" && stow --no-folding -R -t "$HOME" "$pkg") || return 1
        echo "restowed $pkg"
    done
}

al () {
  local aliasName=$1
  shift
  echo "alias $aliasName='$*'" >> ~/.oh-my-zsh/custom/aliases.zsh
  source ~/.zshrc
}

# Runs one Jest test file and lists only pass/fail per test, plus totals.
# Usage: jt <test-file> [extra jest args]   (run from the package dir, e.g. apps/web)
jt() {
    local log=/tmp/jest-${1:t:r}.log
    npx jest "$@" --coverage=false --silent --verbose > "$log" 2>&1
    grep -E "^ +(✓|✕)|^Test Suites:|^Tests:|^Time:" "$log"
    echo "Full output: $log"
}
# Runs fastfetch with the distro's image logo, ~/.config/fastfetch/<id>.png
fastfetch() {
    local id img
    for id in $(. /etc/os-release; echo $ID $ID_LIKE); do
        img="$HOME/.config/fastfetch/$id.png"
        if [ -f "$img" ]; then
            command fastfetch --logo-type kitty-direct --logo "$img" --logo-width 16 --logo-height 8 "$@"
            return
        fi
    done
    command fastfetch "$@"
}

ssh() {
  printf '\033]11;#301515\007'
  command ssh "$@"
  printf '\033]111\007'
}
