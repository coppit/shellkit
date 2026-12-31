#!/usr/bin/env bash
########################################################################################################################
#
# install-tools.sh: install the tools this shell setup uses. It's safe to run any number of times.
#
#   curl -fsSL https://raw.githubusercontent.com/coppit/shellkit/main/install-tools.sh | bash
#   curl -fsSL https://raw.githubusercontent.com/coppit/shellkit/main/install-tools.sh | bash -s -- --upgrade
#
# Uses Homebrew on macOS, and apt-get or dnf on Linux, asking for sudo when it isn't run as root. Tools that a host's
# package manager lacks, or every tool on a host without one (Slackware, Unraid), come from their GitHub releases
# instead, and go in BIN_DIR. On macOS it also installs osxphotos with pipx, and makes Homebrew's bash the login shell.
#
# Without --upgrade, tools that are already installed are left alone. With it, they're upgraded to their newest
# versions too: with Homebrew, pipx and dnf, and by downloading again the ones in BIN_DIR. (apt-get always installs the
# newest version.)
#
########################################################################################################################

# Where tools from GitHub go. bashrc.common puts it on PATH.
BIN_DIR=${BIN_DIR:-$HOME/.local/bin}

# Homebrew formulae and casks for macOS
BREW_FORMULAE=(bash coreutils bat git lesspipe vim hexyl rclone yt-dlp ffmpeg glow scc ncdu pipx)
BREW_CASKS=(macvim)

# Packages for Debian and Ubuntu, and for Fedora
APT_PACKAGES=(bash curl coreutils bat git vim hexyl perl rclone yt-dlp ffmpeg ncdu python3-rich)
DNF_PACKAGES=(bash curl coreutils bat git lesspipe vim-enhanced hexyl perl rclone yt-dlp ffmpeg-free ncdu python3-rich)

# Tools to get from GitHub when they aren't installed after the package manager runs: command, then the repository and
# a regular expression for its release asset. OS (Linux or Darwin), ARCH (x86_64 or arm64) and RUST_ARCH (x86_64 or
# aarch64) are filled in. bat and hexyl only come from here on Linux, since Homebrew always has them on macOS.
RELEASE_TOOLS=(
  'scc   boyter/scc          scc_OS_ARCH\.tar\.gz'
  'glow  charmbracelet/glow  glow_[0-9.]+_OS_ARCH\.tar\.gz'
  'bat   sharkdp/bat         bat-v[0-9.]+-RUST_ARCH-unknown-linux-musl\.tar\.gz'
  'hexyl sharkdp/hexyl       hexyl-v[0-9.]+-RUST_ARCH-unknown-linux-musl\.tar\.gz'
)

# lesspipe.sh is a single script, so it comes straight from the repository
LESSPIPE_URL=https://raw.githubusercontent.com/wofr06/lesspipe/master/lesspipe.sh

#-----------------------------------------------------------------------------------------------------------------------

# 1 when run with --upgrade
upgrade=0

#-----------------------------------------------------------------------------------------------------------------------

say() { echo "install-tools: $*" >&2; }

#-----------------------------------------------------------------------------------------------------------------------

# Write URL to stdout. GitHub's API allows few anonymous requests per IP address, and CI runners share theirs, so
# requests to it use GITHUB_TOKEN if it's set. The token goes to no other host.
download() {
  local auth=()
  [[ -n $GITHUB_TOKEN && $1 == https://api.github.com/* ]] && auth=(--header "Authorization: Bearer $GITHUB_TOKEN")

  if command -v curl >/dev/null; then
    curl -fsSL --max-time 300 "${auth[@]}" "$1"
  elif command -v wget >/dev/null; then
    wget -qO- --timeout=300 "${auth[@]}" "$1"
  else
    say "Need curl or wget to download $1"
    return 1
  fi
}

#-----------------------------------------------------------------------------------------------------------------------

# Run a command as root. stdin is closed, since it may be this script when it's piped into bash.
as_root() {
  if (( EUID == 0 )); then
    "$@" < /dev/null
  else
    sudo "$@" < /dev/null
  fi
}

#-----------------------------------------------------------------------------------------------------------------------

install_with_brew() {
  if ! command -v brew >/dev/null; then
    say "Homebrew is missing. Install it from https://brew.sh, then run this again."
    exit 1
  fi

  brew install "${BREW_FORMULAE[@]}" < /dev/null || say "Some Homebrew formulae failed to install"
  brew install --cask "${BREW_CASKS[@]}" < /dev/null || say "Some Homebrew casks failed to install"

  if (( upgrade )); then
    brew upgrade "${BREW_FORMULAE[@]}" < /dev/null || say "Some Homebrew formulae failed to upgrade"
    brew upgrade --cask "${BREW_CASKS[@]}" < /dev/null || say "Some Homebrew casks failed to upgrade"
  fi

  if ! command -v osxphotos >/dev/null; then
    pipx install osxphotos < /dev/null || say "Could not install osxphotos"
  elif (( upgrade )); then
    pipx upgrade osxphotos < /dev/null || say "Could not upgrade osxphotos"
  fi

  use_brew_bash
}

#-----------------------------------------------------------------------------------------------------------------------

# Make Homebrew's bash the login shell. macOS's own bash is 3.2, too old for bashrc.common.
use_brew_bash() {
  local bash current
  bash=$(brew --prefix)/bin/bash
  current=$(dscl . -read "/Users/$USER" UserShell 2>/dev/null | sed 's/^UserShell: //')
  [[ -x $bash && $current != "$bash" ]] || return

  say "Making $bash your login shell. sudo may ask for your password."
  grep -qxF "$bash" /etc/shells || echo "$bash" | sudo tee -a /etc/shells > /dev/null || return
  sudo chsh -s "$bash" "$USER" && say "Your login shell is now $bash. Open a new terminal window to use it."
}

#-----------------------------------------------------------------------------------------------------------------------

# install_from_release COMMAND REPO ASSET_REGEX: put COMMAND from the newest GitHub release of REPO in BIN_DIR
install_from_release() {
  local name=$1 repo=$2 pattern=$3 release url tmp file
  local os arch rust_arch

  os=$(uname -s)

  case $(uname -m) in
    x86_64|amd64) arch=x86_64 rust_arch=x86_64 ;;
    aarch64|arm64) arch=arm64 rust_arch=aarch64 ;;
    *) say "No $name download for $(uname -m)"; return 1 ;;
  esac

  if [[ $pattern == *linux* && $os != Linux ]]; then
    say "No $name download for $os"
    return 1
  fi

  pattern=${pattern//RUST_ARCH/$rust_arch}
  pattern=${pattern//ARCH/$arch}
  pattern=${pattern//OS/$os}

  release=$(download "https://api.github.com/repos/$repo/releases/latest") ||
    { say "Could not install $name: looking up the latest $repo release on GitHub failed"; return 1; }

  url=$(grep -o '"browser_download_url": *"[^"]*"' <<< "$release" | sed 's/.*"\(https[^"]*\)"/\1/' |
        grep -E "/$pattern\$" | head -n 1)

  if [[ -z $url ]]; then
    say "No $name download in the latest $repo release for $os $arch"
    return 1
  fi

  tmp=$(mktemp -d) || return
  download "$url" | tar -xzf - -C "$tmp" || { rm -rf "$tmp"; say "Could not download $url"; return 1; }
  file=$(find "$tmp" -type f -name "$name" | head -n 1)

  if [[ -z $file ]]; then
    rm -rf "$tmp"
    say "$url has no $name in it"
    return 1
  fi

  mkdir -p "$BIN_DIR" && install -m 755 "$file" "$BIN_DIR/$name"
  rm -rf "$tmp"
  say "Installed $name from $url"
}

#-----------------------------------------------------------------------------------------------------------------------

# needs_download COMMAND: true if COMMAND is missing, or if it's one of ours in BIN_DIR and this run upgrades
needs_download() {
  command -v "$1" >/dev/null || return 0
  (( upgrade )) && [[ -x $BIN_DIR/$1 ]]
}

#-----------------------------------------------------------------------------------------------------------------------

# Tools that the package manager didn't provide
install_missing_from_github() {
  local tool name repo pattern

  if needs_download lesspipe.sh; then
    mkdir -p "$BIN_DIR" &&
      download "$LESSPIPE_URL" > "$BIN_DIR/lesspipe.sh.new" &&
      chmod 755 "$BIN_DIR/lesspipe.sh.new" &&
      mv -f "$BIN_DIR/lesspipe.sh.new" "$BIN_DIR/lesspipe.sh" &&
      say "Installed lesspipe.sh from $LESSPIPE_URL" ||
      { rm -f "$BIN_DIR/lesspipe.sh.new"; say "Could not install lesspipe.sh"; }
  fi

  for tool in "${RELEASE_TOOLS[@]}"; do
    read -r name repo pattern <<< "$tool"

    # Debian and Ubuntu install bat as batcat
    needs_download "$name" || continue
    [[ $name == bat ]] && command -v batcat >/dev/null && continue

    # A script in BIN_DIR is a wrapper someone wrote, such as Unraid's docker wrapper for glow, not a release binary
    [[ -f $BIN_DIR/$name && $(head -c 2 "$BIN_DIR/$name") == '#!' ]] && continue

    install_from_release "$name" "$repo" "$pattern"
  done
}

#-----------------------------------------------------------------------------------------------------------------------

# Advice for what this script can't do itself
report() {
  local tool missing=()

  for tool in git rclone yt-dlp ffmpeg perl python3 vim; do
    command -v "$tool" >/dev/null || missing+=("$tool")
  done

  if (( ${#missing[@]} )); then
    say "Still missing, so install these some other way if you need them: ${missing[*]}"
  fi

  if [[ -f /etc/unraid-version ]]; then
    say "On Unraid, /root starts empty after each boot, so copy what's in $BIN_DIR to the flash drive and restore it" \
        "from /boot/config/go."
  fi
}

#-----------------------------------------------------------------------------------------------------------------------

# Everything runs from here, so that bash has read the whole script before it starts. That matters when it's piped into
# bash.
main() {
  case $1 in
    '') ;;
    --upgrade) upgrade=1 ;;
    *) say "Usage: install-tools.sh [--upgrade]"; exit 1 ;;
  esac

  if [[ $(uname) == Darwin ]]; then
    install_with_brew
  elif command -v apt-get >/dev/null; then
    as_root apt-get update -q &&
      as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -q "${APT_PACKAGES[@]}" ||
      say "Some packages failed to install"
  elif command -v dnf >/dev/null; then
    as_root dnf install -y -q "${DNF_PACKAGES[@]}" || say "Some packages failed to install"
    (( upgrade )) && { as_root dnf upgrade -y -q "${DNF_PACKAGES[@]}" || say "Some packages failed to upgrade"; }
  else
    say "No package manager that this script knows, so tools come from GitHub only"
  fi

  hash -r
  install_missing_from_github
  report
  say "Done"
}

main "$@"
