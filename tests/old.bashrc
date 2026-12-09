#!/bin/bash

# Set this to something useful
export HOSTNAME=oldhost

#-----------------------------------------------------------------------------------------------------------------------

# Shared definitions. Download them if missing; after that, bashrc.common keeps itself up to date.
_common=${XDG_CONFIG_HOME:-$HOME/.config}/bash/bashrc.common
if [[ ! -f $_common ]]; then
  echo "Downloading $_common ..." >&2
  mkdir -p "${_common%/*}" && curl -fsSL --max-time 20 -o "$_common.new" https://example.com/bashrc.common &&
    [[ -s $_common.new ]] && bash -n "$_common.new" && mv "$_common.new" "$_common" ||
    echo "WARNING: Could not download $_common" >&2
  rm -f "$_common.new"
fi

[[ -f $_common ]] && source "$_common"
unset _common

#-----------------------------------------------------------------------------------------------------------------------

# Add host-specific stuff here

alias host-specific='echo hi'
