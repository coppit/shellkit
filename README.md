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

This puts the setup in `~/.local/share/coppit` and makes `~/.bashrc` load it. A `~/.bashrc` from the old Google Drive
setup keeps its host-specific settings. Any other `~/.bashrc` is moved to `~/.bashrc.pre-coppit`, so copy anything
host-specific from it to the end of the new one. Running the command again is harmless.

The setup uses git when it's installed, and otherwise downloads a tarball. Interactive shells check for updates once a
day in the background. Run `coppit-update` to update right away.

To make a change, edit a clone of this repository and push. Don't edit `~/.local/share/coppit`, because updates
replace it.

## What a host needs

Required:

- bash 4 or later. macOS ships 3.2, so install Homebrew's `bash` and make it your login shell.
- curl (or wget, for installing)
- [bat](https://github.com/sharkdp/bat), the pager for everything
- GNU `dircolors` and `ls`. On macOS, install Homebrew's `coreutils`, which this setup puts first on PATH without the
  `g` prefix.

Recommended:

- git. On macOS it comes with the Xcode command line tools (`xcode-select --install`).
- [lesspipe.sh](https://github.com/wofr06/lesspipe), which `lesspipe-sniff` hands most input to, so `less` can show
  archives, documents and colorized source
- Vim 9.1.0327 or later, which reads `~/.config/vim/vimrc`. Older versions ignore it.
- [hexyl](https://github.com/sharkdp/hexyl) and perl, or else a recent `xxd`, for hex dumps of binaries in `less`
- [rclone](https://rclone.org), for `mergedirs`
- Homebrew on macOS, which this setup puts on PATH when it's in `/opt/homebrew`

Only some commands need these: `scc` (`count_loc`), `ncdu`, docker (`dlmp3`, `docker_cleanup`), and
`opendiff` (`fdiff` on macOS).

## Host `.bashrc`

[bashrc.template](bashrc.template) is what a new host gets. It sets `HOSTNAME` for the prompt, loads the shared
setup, and leaves a section at the end for host-specific settings.

## Commands

- `lesspipe-sniff` sits in front of `lesspipe.sh` in `LESSOPEN`. For piped input it guesses the type from the content,
  so `grepmail ... | less` gets mail highlighting. It shows opaque binaries as a hex dump that fits the window. Run
  with `SNIFF_DEBUG=1` to see what it decided, and see the comments at the top for its other settings.
- `mergedirs SRC... DEST` moves files and folders into DEST, merging into folders that already exist and never
  overwriting a file. It lists what it left behind.
- `coppit-update` updates this setup now.

## Shell functions

- `dirsize [PATH...]` shows the 10 biggest items in the current folder, or of the given paths.
- `fdiff FILE1 FILE2 [MERGEFILE]` compares two files in a GUI: FileMerge on macOS, and `vim -d` elsewhere.
- `kill-runaway NAME` kills processes named NAME that use more than 99% CPU over 10 seconds.
- `fsusage_top [N]` shows which files are hit hardest on disk, from N lines of `fs_usage` (macOS, needs sudo).
- `dlmp3 URL...` downloads audio as mp3 with yt-dlp, run in docker.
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
- `docker_cleanup` removes dangling images, and `count_loc` counts lines of code with `scc`.

## Other shell settings

- PATH gets this setup's `bin`, `~/bin`, Homebrew, and GNU coreutils on macOS. Perl modules come from a local::lib in
  `~/.local/share/perl5` when it exists.
- `bat` is the pager for everything, including git. `less` is case-insensitive, keeps colors and goes through
  `lesspipe-sniff`.
- History is shared between shells as soon as each command runs, keeps a million entries with timestamps, and lives
  in `~/.local/state/bash/history`.
- Ctrl-W deletes back to the previous space or `/`, and treats an escaped space as part of a word.
- Tab completion ignores case, lists the choices on the first press, and skips hidden files unless you type the dot.
- Misspelled `cd` folders are corrected, and mail checks are off.
- Tools that would put dotfiles in `$HOME` (less, Python, npm, Bundler, Keras, Android, libdvdcss, cpanm, wget) use
  `~/.config`, `~/.local/share`, `~/.local/state` and `~/.cache` instead.
- The prompt is green `[user@host] folder` on its own line, with `$` on the next.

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
