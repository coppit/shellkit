# shellkit

My bash, readline and Vim setup, plus a few commands I want on every macOS and Linux account.

## Installing

```bash
curl -fsSL https://raw.githubusercontent.com/coppit/shellkit/main/install.sh | bash
```

On a host without curl:

```bash
wget -qO- https://raw.githubusercontent.com/coppit/shellkit/main/install.sh | bash
```

This puts the setup in `~/.local/share/shellkit` and makes `~/.bashrc` load it. A `~/.bashrc` from an older version of
this setup gets the current shared section and keeps everything else. Any other `~/.bashrc` is moved to
`~/.bashrc.pre-shellkit`, so copy anything host-specific from it to the end of the new one. Running the command again
is harmless.

The setup uses git when it's installed, and otherwise downloads a tarball. Interactive shells check for updates once a
day in the background. Run `shellkit-update` to update right away.

To make a change, edit a clone of this repository and push. Don't edit `~/.local/share/shellkit`, because updates
replace it.

To make your own version, fork this repository, and change `REPO` in `install.sh` and the URL in `bashrc.template` and
in the commands above to point at your fork.

## What a host needs

Required:

- bash 4 or later. macOS ships 3.2, so install Homebrew's `bash` and make it your login shell.
- curl (or wget, for installing)
- [bat](https://github.com/sharkdp/bat), the pager for everything. Where it's installed as `batcat` (Debian, Ubuntu),
  the setup links `bat` to it.
- GNU `dircolors` and `ls`. On macOS, Homebrew's `coreutils` installs them with a `g` prefix, and this setup puts the
  unprefixed versions first on PATH.

Recommended:

- git. On macOS it comes with the Xcode command line tools (`xcode-select --install`).
- [lesspipe.sh](https://github.com/wofr06/lesspipe), which `lesspipe-sniff` hands most input to, so `less` can show
  archives, documents and colorized source
- Vim 9.1.0327 or later, which reads `~/.config/vim/vimrc`. Older versions ignore it.
- [hexyl](https://github.com/sharkdp/hexyl) and perl, or else a recent `xxd`, for hex dumps of binaries in `less`
- [rclone](https://rclone.org), for `mergedirs`
- [yt-dlp](https://github.com/yt-dlp/yt-dlp) and ffmpeg, for `dlmp3`
- Python 3, for `nearest_color` and `python_profile`. `python_profile` also needs the `rich` package
  (`pip install rich`).
- Homebrew on macOS, which this setup puts on PATH when it's in `/opt/homebrew`
- [glow](https://github.com/charmbracelet/glow), for reading Markdown in the terminal
- [MacVim](https://macvim.org) on macOS. The setup adds `mvim` and `mvimdiff` commands when it's installed.

Only some commands need these: `scc` (`count_loc`), `ncdu`, docker (`docker_cleanup`), and `opendiff` (`fdiff` on
macOS, from Xcode).

### Installing the tools

macOS, with [Homebrew](https://brew.sh):

```bash
brew install bash coreutils bat git lesspipe vim hexyl rclone yt-dlp ffmpeg glow scc ncdu && brew install --cask macvim
```

Then make Homebrew's bash your login shell:

```bash
echo /opt/homebrew/bin/bash | sudo tee -a /etc/shells && chsh -s /opt/homebrew/bin/bash
```

Debian and Ubuntu:

```bash
sudo apt-get install bash curl coreutils bat git vim hexyl perl rclone yt-dlp ffmpeg ncdu python3-rich
```

Fedora:

```bash
sudo dnf install bat git lesspipe vim-enhanced hexyl perl rclone yt-dlp ffmpeg-free ncdu python3-rich
```

Debian and Ubuntu don't package lesspipe.sh, so install it from [its GitHub page](https://github.com/wofr06/lesspipe).
`scc` isn't packaged on Linux either; see [its releases](https://github.com/boyter/scc/releases).

On a Mac, [osxphotos](https://github.com/RhetTbull/osxphotos) is a handy extra for exporting from Photos:
`pipx install osxphotos`.

## Host `.bashrc`

[bashrc.template](bashrc.template) is what a new host gets. It loads the shared setup, and leaves a section at the end
for host-specific settings.

## Commands

- `lesspipe-sniff` sits in front of `lesspipe.sh` in `LESSOPEN`. For piped input it guesses the type from the content,
  so `grepmail ... | less` gets mail highlighting. It shows opaque binaries as a hex dump that fits the window. Run
  with `SNIFF_DEBUG=1` to see what it decided, and see the comments at the top for its other settings.
- `mergedirs SRC... DEST` moves files and folders into DEST, merging into folders that already exist and never
  overwriting a file. It lists what it left behind.
- `nearest_color COLOR` finds the X11 color names nearest to a color given as hex, RGB or a name, or picked on screen
  with `--pick`.
- `python_profile [OPTIONS] SCRIPT [ARGS...]` profiles a Python program by sampling its threads' stacks, and reports
  time per function, per line, per package, or as call trees. Results are cached, so trying another report doesn't
  re-run the program.
- `shellkit-update` updates this setup now.

## Shell functions

- `dirsize [PATH...]` shows the 10 biggest items in the current folder, or of the given paths.
- `fdiff FILE1 FILE2 [MERGEFILE]` compares two files in a GUI: FileMerge on macOS, and `vim -d` elsewhere.
- `kill-runaway NAME` kills processes named NAME that use more than 99% CPU over 10 seconds.
- `fsusage_top [N]` shows which files are hit hardest on disk, from N lines of `fs_usage` (macOS, needs sudo).
- `dlmp3 URL...` downloads the audio of each URL as an mp3, with yt-dlp.
- `locate` searches with Spotlight on macOS.
- `path_prepend DIR...` adds folders to the front of PATH, skipping missing ones and duplicates.

## Aliases

- `ls` adds type markers, color and shell-style quoting; `ll` is a long listing with folders first.
- `cp` and `mv` ask before overwriting.
- `grep` and `diff` skip `.git`, `.svn` and `CVS` folders, and `grep` uses color.
- `vi` and `vimdiff` start Vim without connecting to X.
- `scp` copies folders and keeps times and modes, quietly.
- `ncdu` stays on one filesystem.
- `wget` keeps its HSTS file in `~/.cache`.
- `docker_cleanup` removes dangling docker images.
- `count_loc` counts lines of code with `scc`.

## Other shell settings

- PATH gets this setup's `bin`, Homebrew, and GNU coreutils on macOS. Perl modules come from a local::lib in
  `~/.local/share/perl5` when it exists.
- `bat` is the pager for everything, including git. `less` is case-insensitive, keeps colors and goes through
  `lesspipe-sniff`.
- `bat` shows files without line numbers, a header or a grid. `glow` wraps Markdown at 120 columns, in its dark style
  without the left margin.
- History is shared between shells as soon as each command runs, keeps a million entries with timestamps, and lives
  in `~/.local/state/bash/history`.
- Ctrl-W deletes back to the previous space or `/`, and treats an escaped space as part of a word.
- Tab completion ignores case, lists the choices on the first press, and skips hidden files unless you type the dot.
- Misspelled `cd` folders are corrected, and mail checks are off.
- Tools that would put dotfiles in `$HOME` (less, Python, npm, Bundler, Keras, Android, libdvdcss, cpanm, wget) use
  `~/.config`, `~/.local/share`, `~/.local/state` and `~/.cache` instead.
- The prompt is green `[user@host] folder` on its own line, with `$` on the next. The host is the name the OS reports,
  without its domain, unless the host's `~/.bashrc` sets `HOSTNAME`.

## Vim

- Starts from Vim's own defaults, with 120-column text, 2-space indents with spaces, and the `torte` colors.
- Searches are case-insensitive unless they have a capital, highlight as you type, and use "very magic" regexes.
  Enter clears the highlighting.
- Typing `- ` at the start of a line makes a `•` bullet, except in Markdown and YAML, and paragraph formatting
  understands bullet lists.
- Tab completes words when there's a word before the cursor, and indents otherwise.
- Ctrl-H/J/K/L move between splits and make the one you land on full height.
- Trailing whitespace is red.
- Register `t` title-cases the line (`@t`).
- Swap, undo and viminfo files go in `~/.local/state/vim`, and backups in a folder per day in `~/.cache/vim/backup`.
- Python files use 4-column tabs. MacVim and Windows GUI windows get sizes and fonts.
