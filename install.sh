#!/usr/bin/env bash
########################################################################################################################
#
# install.sh: install or update this shell setup in ~/.local/share/shellkit, and link it into place. It's safe to run
# any number of times. A new host needs only:
#
#   curl -fsSL https://raw.githubusercontent.com/coppit/shellkit/main/install.sh | bash
#
# That also sets up ~/.bashrc to load the setup. A ~/.bashrc from an older version of this setup gets the current
# shared section and keeps the rest; any other ~/.bashrc is moved to ~/.bashrc.pre-shellkit and replaced with
# bashrc.template.
#
# With --update, only the files and links are updated, and ~/.bashrc is left alone. bashrc.common runs that once a day
# in the background, and the shellkit-update command runs it on demand.
#
# Uses git when it's installed, and otherwise downloads a tarball with curl or wget. A tarball install becomes a git
# clone on the first update after git is installed.
#
########################################################################################################################

# GitHub repository to install from (owner/name). A fork changes this, and the URL in bashrc.template.
REPO=coppit/shellkit

# Branch to install
BRANCH=main

# Where to install. Each host's ~/.bashrc sources bashrc.common from here.
DIR=${XDG_DATA_HOME:-$HOME/.local/share}/shellkit

#-----------------------------------------------------------------------------------------------------------------------

say() { echo "shellkit: $*" >&2; }

#-----------------------------------------------------------------------------------------------------------------------

# macOS has a /usr/bin/git stub that pops up an installer dialog until the Xcode command line tools are installed, so
# that counts as no git.
have_git() {
  command -v git >/dev/null || return 1
  [[ $(uname) == Darwin && $(command -v git) == /usr/bin/git ]] || return 0
  xcode-select -p >/dev/null 2>&1
}

#-----------------------------------------------------------------------------------------------------------------------

# Write URL to stdout
download() {
  if command -v curl >/dev/null; then
    curl -fsSL --max-time 60 "$1"
  elif command -v wget >/dev/null; then
    wget -qO- --timeout=60 "$1"
  else
    say "Need git, curl or wget to download $1"
    return 1
  fi
}

#-----------------------------------------------------------------------------------------------------------------------

# Swap a freshly fetched copy into place. Running shells don't mind, since they've already read their files.
replace_dir() {
  local new=$1 old=$DIR.old.$$

  if [[ ! -f $new/bashrc.common ]]; then
    say "The download of $REPO is incomplete"
    rm -rf "$new"
    return 1
  fi

  if [[ -e $DIR ]]; then
    mv "$DIR" "$old" || { rm -rf "$new"; return 1; }
  fi

  mv "$new" "$DIR" || { mv "$old" "$DIR"; return 1; }
  rm -rf "$old"
}

#-----------------------------------------------------------------------------------------------------------------------

# Install or update the files in DIR
fetch() {
  local new=$DIR.new.$$
  mkdir -p "${DIR%/*}" || return

  if [[ -d $DIR/.git ]]; then
    have_git || { say "$DIR is a git clone, but git isn't available"; return 1; }
    git -C "$DIR" pull -q --ff-only
  elif have_git; then
    git clone -q --branch "$BRANCH" "https://github.com/$REPO.git" "$new" || { rm -rf "$new"; return 1; }
    replace_dir "$new"
  else
    mkdir -p "$new" || return

    if ! download "https://github.com/$REPO/archive/refs/heads/$BRANCH.tar.gz" |
         tar -xzf - -C "$new" --strip-components=1; then
      rm -rf "$new"
      return 1
    fi

    replace_dir "$new"
  fi
}

#-----------------------------------------------------------------------------------------------------------------------

# Make FILE a symlink to TARGET. A file that's in the way is moved to FILE.pre-shellkit.
link() {
  local target=$1 file=$2
  [[ -L $file && $(readlink "$file") == "$target" ]] && return
  mkdir -p "${file%/*}" || return

  if [[ -L $file ]]; then
    rm -f "$file"
  elif [[ -e $file ]]; then
    mv -f "$file" "$file.pre-shellkit" || return
  fi

  ln -s "$target" "$file"
}

#-----------------------------------------------------------------------------------------------------------------------

# Links that put the files where tools look for them. bashrc.common uses the rest straight from DIR.
setup() {
  # Only the vimrc is linked, not ~/.config/vim as a whole, so that spell files and anything else Vim writes there stay
  # with the host instead of landing in the repository.
  link "$DIR/config/vim/vimrc" "${XDG_CONFIG_HOME:-$HOME/.config}/vim/vimrc"

  # Vim prefers ~/.vimrc over ~/.config/vim/vimrc, so move an old one out of the way
  if [[ -f ~/.vimrc && ! -L ~/.vimrc ]]; then
    mv -f ~/.vimrc ~/.vimrc.pre-shellkit
  fi

  # MacVim's command line launchers. Links like these depend on the host, so .gitignore lists them.
  local mvim=/Applications/MacVim.app/Contents/bin/mvim name

  for name in mvim mvimdiff; do
    if [[ -x $mvim ]]; then
      link "$mvim" "$DIR/bin/$name"
    elif [[ -L $DIR/bin/$name ]]; then
      rm -f "$DIR/bin/$name"
    fi
  done

  # Debian and Ubuntu install bat as batcat
  if ! command -v bat >/dev/null && command -v batcat >/dev/null; then
    link "$(command -v batcat)" "$DIR/bin/bat"
  fi
}

#-----------------------------------------------------------------------------------------------------------------------

# Make ~/.bashrc load bashrc.common from DIR. The section from "# Shared definitions" to its "unset _..." line belongs
# to this setup: it's replaced with bashrc.template's whenever they differ, and everything around it is kept.
install_bashrc() {
  local rc=$HOME/.bashrc template=$DIR/bashrc.template new=$HOME/.bashrc.new.$$

  if [[ -f $rc ]] && grep -q '^# Shared definitions' "$rc" && grep -q '^unset _' "$rc"; then
    awk 'NR == FNR { block = block $0 "\n"; next }
         /^# Shared definitions/ { printf "%s", block; skip = 1 }
         !skip { print }
         skip && /^unset _/ { skip = 0 }' \
        <(sed -n '/^# Shared definitions/,/^unset _/p' "$template") "$rc" > "$new"

    if cmp -s "$new" "$rc"; then
      rm -f "$new"
      return
    fi

    bash -n "$new" && mv -f "$new" "$rc" || { rm -f "$new"; say "Could not update $rc"; return 1; }
    say "Updated $rc to load $DIR/bashrc.common"
    return
  fi

  cp "$template" "$new" || return

  if [[ -e $rc ]]; then
    mv -f "$rc" "$rc.pre-shellkit" || return
    say "Moved your old $rc to $rc.pre-shellkit. Copy anything host-specific from it to the end of the new one."
  fi

  mv -f "$new" "$rc"
  say "Installed $rc"
}

#-----------------------------------------------------------------------------------------------------------------------

# Login shells (macOS Terminal, ssh) read ~/.bash_profile, ~/.bash_login or ~/.profile instead of ~/.bashrc. Make sure
# one of them reads ~/.bashrc.
install_bash_profile() {
  local f

  for f in ~/.bash_profile ~/.bash_login; do
    [[ -e $f ]] || continue
    grep -q bashrc "$f" || say "$f exists but doesn't load ~/.bashrc, so login shells won't get this setup"
    return
  done

  [[ -f ~/.profile ]] && grep -q bashrc ~/.profile && return

  cat > ~/.bash_profile <<'EOF'
# Login shells read this file instead of ~/.bashrc, so load ~/.profile and ~/.bashrc from here
[[ -f ~/.profile ]] && source ~/.profile
[[ -f ~/.bashrc ]] && source ~/.bashrc
EOF
  say "Created ~/.bash_profile to load ~/.bashrc in login shells"
}

#-----------------------------------------------------------------------------------------------------------------------

# Everything runs from here, so that bash has read the whole script before it starts. That matters when it's piped into
# bash, and when an update replaces this file while it runs.
main() {
  local update=0

  case $1 in
    '') ;;
    --update) update=1 ;;
    *) say "Usage: install.sh [--update]"; exit 1 ;;
  esac

  # Everything here is sourced or run by the user's shells, so others must not be able to change it. Unraid's root
  # shell has a umask of 0.
  umask 022

  fetch || { say "Could not install or update $DIR"; exit 1; }
  setup

  (( update )) && return

  install_bashrc
  install_bash_profile
  say "Done. Start a new shell to use it."
}

main "$@"
