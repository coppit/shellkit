#!/usr/bin/env bash
########################################################################################################################
#
# test.sh: install this checkout into throwaway home folders the way a real host would, and check the result. Nothing
# outside a temporary folder is touched, and nothing is downloaded: stand-ins for curl and wget serve install.sh and
# the tarball from this checkout, and git clones come from a local copy of it.
#
#   tests/test.sh
#
# Checks for commands whose tools this host lacks are skipped, and say so.
#
########################################################################################################################

# Required commands that may be missing on this host, separated by spaces. bashrc.common's warning about them isn't a
# failure.
ALLOWED_MISSING=${ALLOWED_MISSING:-}

#-----------------------------------------------------------------------------------------------------------------------

set -u

# The throwaway homes get the default XDG folders. GitHub's runners set some of these to the runner's own home.
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK=$(mktemp -d "${TMPDIR:-/tmp}/shellkit-test.XXXXXX") || exit 1
trap 'rm -rf "$WORK"' EXIT

RAW_URL=https://raw.githubusercontent.com/coppit/shellkit/main/install.sh
TARBALL_URL=https://github.com/coppit/shellkit/archive/refs/heads/main.tar.gz

failures=0

#-----------------------------------------------------------------------------------------------------------------------

pass() { echo "ok - $1"; }
fail() { echo "not ok - $1"; failures=$((failures + 1)); }
skip() { echo "skip - $1"; }

# check DESCRIPTION COMMAND...: pass if COMMAND succeeds
check() {
  local description=$1
  shift

  if "$@"; then
    pass "$description"
  else
    fail "$description"
  fi
}

#-----------------------------------------------------------------------------------------------------------------------

# What GitHub would serve: install.sh, and a tarball of this checkout with the same top folder GitHub uses
make_downloads() {
  mkdir -p "$WORK/serve" "$WORK/src/shellkit-main" "$WORK/shims" || exit 1
  tar -C "$REPO" --exclude=.git -cf - . | tar -C "$WORK/src/shellkit-main" -xf - || exit 1
  tar -C "$WORK/src" -czf "$WORK/serve/main.tar.gz" shellkit-main || exit 1
  cp "$REPO/install.sh" "$WORK/serve/install.sh" || exit 1

  # Stand-ins for whichever of curl and wget this host has. Both take the URL last.
  local tool
  for tool in curl wget; do
    command -v "$tool" >/dev/null || continue

    cat > "$WORK/shims/$tool" <<EOF
#!/bin/sh
for url; do :; done
case \$url in
  $RAW_URL) exec cat "$WORK/serve/install.sh" ;;
  $TARBALL_URL) exec cat "$WORK/serve/main.tar.gz" ;;
esac
echo "test $tool: unexpected URL \$url" >&2
exit 22
EOF
    chmod +x "$WORK/shims/$tool"
  done
}

#-----------------------------------------------------------------------------------------------------------------------

# A folder of links to every command on PATH except git, for testing hosts without git
make_nogit_path() {
  local dir file
  mkdir -p "$WORK/nogit" || exit 1

  local IFS=:
  for dir in $PATH; do
    for file in "$dir"/*; do
      [[ -x $file && ! -d $file && ${file##*/} != git ]] || continue
      [[ -e $WORK/nogit/${file##*/} ]] || ln -s "$file" "$WORK/nogit/${file##*/}"
    done
  done
}

#-----------------------------------------------------------------------------------------------------------------------

# A git repository standing in for github.com/coppit/shellkit, and a git config that sends clones there
make_git_repo() {
  mkdir -p "$WORK/git" || exit 1
  tar -C "$WORK/src/shellkit-main" -cf - . | tar -C "$WORK/git" -xf - || exit 1

  export GIT_CONFIG_GLOBAL=$WORK/gitconfig
  git config --global url."$WORK/git".insteadOf https://github.com/coppit/shellkit.git
  git config --global user.name test
  git config --global user.email test@example.com
  git config --global init.defaultBranch main

  git -C "$WORK/git" init -q && git -C "$WORK/git" add -A && git -C "$WORK/git" commit -qm test || exit 1
}

#-----------------------------------------------------------------------------------------------------------------------

# fetch URL: download with whichever stand-in exists, the way the README's one-liners do
fetch() {
  if [[ -x $WORK/shims/curl ]]; then
    "$WORK/shims/curl" -fsSL "$1"
  else
    "$WORK/shims/wget" -qO- "$1"
  fi
}

#-----------------------------------------------------------------------------------------------------------------------

# new_home NAME: an empty home folder
new_home() {
  local home=$WORK/homes/$1
  mkdir -p "$home" || exit 1
  echo "$home"
}

#-----------------------------------------------------------------------------------------------------------------------

# start_shell HOME [PATH]: run an interactive shell in HOME that reports on its setup. Its report goes in
# HOME/report, and anything unexpected on stderr in HOME/errors.
start_shell() {
  local home=$1 path=${2:-$PATH} missing

  HOME=$home PATH=$path bash -i -c '
    echo "functions: $(type -t path_prepend) $(type -t shellkit-update) $(type -t dlmp3) $(type -t dirsize)"
    echo "lesspipe-sniff: $(command -v lesspipe-sniff)"
    echo "inputrc: $INPUTRC"
    echo "bat: $(command -v bat)"
    echo "ps1: $PS1"
  ' > "$home/report" 2> "$home/stderr" < /dev/null

  # Messages from an interactive shell that has no terminal, and warnings about tools this host is allowed to lack
  cp "$home/stderr" "$home/errors"
  for missing in 'cannot set terminal process group' 'no job control' 'line editing not enabled' \
                 'Inappropriate ioctl'; do
    grep -v "$missing" "$home/errors" > "$home/errors.new"
    mv "$home/errors.new" "$home/errors"
  done

  for missing in $ALLOWED_MISSING; do
    grep -v "Required command '$missing'" "$home/errors" > "$home/errors.new"
    mv "$home/errors.new" "$home/errors"
  done
}

#-----------------------------------------------------------------------------------------------------------------------

# A fresh install on a host without git, then the first shell there
test_fresh_install() {
  local home dir
  home=$(new_home fresh)
  dir=$home/.local/share/shellkit

  fetch "$RAW_URL" | HOME=$home PATH=$WORK/shims:$WORK/nogit bash > "$home/install.out" 2>&1
  check "tarball install without git" test -f "$dir/bashrc.common" -a ! -d "$dir/.git"
  check "commands are executable" test -x "$dir/bin/lesspipe-sniff" -a -x "$dir/bin/mergedirs"
  check "~/.bashrc loads the setup" grep -q '^unset _shellkit' "$home/.bashrc"
  check "~/.bash_profile loads ~/.bashrc" grep -q bashrc "$home/.bash_profile"
  check "vimrc is linked" test "$(readlink "$home/.config/vim/vimrc")" = "$dir/config/vim/vimrc"

  # A fresh stamp keeps the shell from updating from the real GitHub in the background
  mkdir -p "$home/.cache" && touch "$home/.cache/shellkit-updated"
  start_shell "$home"

  check "shell starts without errors" test ! -s "$home/errors"
  [[ -s $home/errors ]] && sed 's/^/    /' "$home/errors"
  check "functions are defined" grep -q '^functions: function function function function$' "$home/report"
  check "commands are on PATH" grep -qx "lesspipe-sniff: $dir/bin/lesspipe-sniff" "$home/report"
  check "INPUTRC is the repo's" grep -qx "inputrc: $dir/config/readline/inputrc" "$home/report"
  check "prompt has the host name" grep -q "@${HOSTNAME%%.*}]" "$home/report"

  if command -v bat >/dev/null || command -v batcat >/dev/null; then
    check "bat is on PATH" grep -q '^bat: /' "$home/report"
  else
    skip "bat is on PATH (no bat here)"
  fi
}

#-----------------------------------------------------------------------------------------------------------------------

# A tarball install becomes a git clone once git is around, and later updates pull
test_git_updates() {
  local home dir
  home=$WORK/homes/fresh
  dir=$home/.local/share/shellkit

  HOME=$home bash "$dir/install.sh" --update > "$home/update.out" 2>&1
  check "update with git turns the install into a clone" test -d "$dir/.git"

  echo "# test change" >> "$WORK/git/README.md"
  git -C "$WORK/git" commit -qam "test change"
  HOME=$home bash "$dir/install.sh" --update >> "$home/update.out" 2>&1
  check "update pulls new commits" \
    test "$(git -C "$dir" rev-parse HEAD)" = "$(git -C "$WORK/git" rev-parse HEAD)"
}

#-----------------------------------------------------------------------------------------------------------------------

# A host whose ~/.bashrc is bashrc.template but has nothing installed, like Unraid after a reboot
test_first_shell_installs() {
  local home
  home=$(new_home first-shell)
  cp "$REPO/bashrc.template" "$home/.bashrc"

  mkdir -p "$home/.cache" && touch "$home/.cache/shellkit-updated"
  start_shell "$home" "$WORK/shims:$PATH"

  check "first shell installs the setup" test -f "$home/.local/share/shellkit/bashrc.common"
  check "first shell loads the setup" grep -q '^functions: function function' "$home/report"
}

#-----------------------------------------------------------------------------------------------------------------------

# The same host while it can't reach GitHub: the host-specific settings, which may use path_prepend, still work
test_first_shell_offline() {
  local home tool
  home=$(new_home offline)
  { cat "$REPO/bashrc.template"; echo 'path_prepend ~/one ~/two'; } > "$home/.bashrc"

  mkdir -p "$WORK/offline" || exit 1
  for tool in curl wget; do
    printf '#!/bin/sh\nexit 6\n' > "$WORK/offline/$tool"
    chmod +x "$WORK/offline/$tool"
  done

  start_shell "$home" "$WORK/offline:$PATH"

  check "offline shell only warns" \
    test "$(sed 's/ .*//' "$home/errors" | tr '\n' ' ')" = "Installing WARNING: "
  check "offline shell has path_prepend" grep -q '^functions: function' "$home/report"
}

#-----------------------------------------------------------------------------------------------------------------------

# Installing over a ~/.bashrc from an older version of the setup keeps its host-specific settings, and rerunning
# changes nothing
test_old_bashrc() {
  local home before
  home=$(new_home old-bashrc)
  cp "$REPO/tests/old.bashrc" "$home/.bashrc"

  fetch "$RAW_URL" | HOME=$home PATH=$WORK/shims:$PATH bash > "$home/install.out" 2>&1
  check "old ~/.bashrc loads the new setup" grep -q '^unset _shellkit' "$home/.bashrc"
  check "old ~/.bashrc drops the old shared section" eval "! grep -q example.com '$home/.bashrc'"
  check "old ~/.bashrc keeps host settings" grep -q '^alias host-specific=' "$home/.bashrc"
  check "old ~/.bashrc keeps HOSTNAME" grep -qx 'export HOSTNAME=oldhost' "$home/.bashrc"
  check "old ~/.bashrc is valid bash" bash -n "$home/.bashrc"

  before=$(cat "$home/.bashrc")
  HOME=$home PATH=$WORK/shims:$PATH bash "$home/.local/share/shellkit/install.sh" > /dev/null 2>&1
  check "rerunning the install changes nothing" test "$(cat "$home/.bashrc")" = "$before"
}

#-----------------------------------------------------------------------------------------------------------------------

# Any other ~/.bashrc is set aside for bashrc.template
test_other_bashrc() {
  local home
  home=$(new_home other-bashrc)
  echo 'alias mine=true' > "$home/.bashrc"

  fetch "$RAW_URL" | HOME=$home PATH=$WORK/shims:$PATH bash > "$home/install.out" 2>&1
  check "other ~/.bashrc is moved aside" grep -q '^alias mine=true' "$home/.bashrc.pre-shellkit"
  check "other ~/.bashrc is replaced by the template" cmp -s "$REPO/bashrc.template" "$home/.bashrc"
}

#-----------------------------------------------------------------------------------------------------------------------

# Quick runs of the commands in bin, where their tools are installed
test_commands() {
  local bin=$REPO/bin out

  out=$("$bin/lesspipe-sniff" "$(command -v ls)" 2>/dev/null | head -n 1)
  check "lesspipe-sniff shows binaries as hex" eval '[[ $out == "==> "*@(hex dump via|binary file, not shown)* ]]'

  if command -v python3 >/dev/null; then
    check "nearest_color names a color" eval '"$bin/nearest_color" 10fe2d | grep -q green'
  else
    skip "nearest_color names a color (no python3)"
  fi

  if command -v python3 >/dev/null && python3 -c 'import rich' 2>/dev/null; then
    printf 'total = sum(i * i for i in range(200000))\n' > "$WORK/busy.py"
    check "python_profile profiles a script" \
      eval '(cd "$WORK" && HOME=$WORK "$bin/python_profile" busy.py > "$WORK/profile.out" 2>&1)'
  else
    skip "python_profile profiles a script (no python3 with rich)"
  fi

  if command -v rclone >/dev/null; then
    mkdir -p "$WORK/merge/src/d" "$WORK/merge/dest/d"
    echo new > "$WORK/merge/src/d/new"
    echo src > "$WORK/merge/src/d/both"
    echo dest > "$WORK/merge/dest/d/both"
    "$bin/mergedirs" "$WORK/merge/src/d" "$WORK/merge/dest" > /dev/null 2>&1
    check "mergedirs moves new files" test -f "$WORK/merge/dest/d/new" -a ! -e "$WORK/merge/src/d/new"
    check "mergedirs never overwrites" test "$(cat "$WORK/merge/dest/d/both")" = dest -a -f "$WORK/merge/src/d/both"
  else
    skip "mergedirs (no rclone)"
  fi
}

#-----------------------------------------------------------------------------------------------------------------------

shopt -s extglob
echo "bash $BASH_VERSION on $(uname -sr)"

make_downloads
make_nogit_path

test_fresh_install

if command -v git >/dev/null; then
  make_git_repo
  test_git_updates
else
  skip "git updates (no git)"
fi

test_first_shell_installs
test_first_shell_offline
test_old_bashrc
test_other_bashrc
test_commands

if (( failures )); then
  echo "$failures failed"
  exit 1
fi

echo "All passed"
