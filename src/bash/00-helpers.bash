#!/usr/bin/env bash
#
# Sharmory — a collection of dev-focused Bash functions
# (ported 1:1 from the Zsh original, functions.zsh)
#
# Requires Bash 4.0+ (uses associative arrays: `local -A`). macOS ships
# Bash 3.2 by default — install a modern Bash via `brew install bash` and
# make sure it comes first in $PATH, or just use it explicitly via
# `/opt/homebrew/bin/bash` / `/usr/local/bin/bash`.
#
# Source this file from your .bashrc:
#   [[ -f ~/.sharmory/functions.bash ]] && source ~/.sharmory/functions.bash
#
# The guard above ensures that if this file has any load-time error,
# it never aborts .bashrc mid-execution (protecting your PATH and plugins).
#
# Optional dependencies used by some functions (all fail gracefully if missing):
#   fzf, jq, eza, gh, tldr, entr/fswatch, httpie, ncdu
#
#########################################################################
# 0. INTERNAL HELPERS
#########################################################################

# Silently unalias any name Sharmory defines as a function.
# Single unalias -- call with all names: one fork instead of 40+.
# This prevents "defining function based on alias" parse errors when a plugin
# manager (oh-my-zsh, Prezto, etc.) has already claimed one of our names.
{{SHARMORY_UNALIAS}}

# Current version — bump this on every release
SHARMORY_VERSION="{{SHARMORY_VERSION}}"

# Path of this file so sharmory-bench can source a clean copy
# (BASH_SOURCE[0] is the path this file was sourced/executed as; resolve it
# to an absolute path the same way Zsh's ${(%):-%x}:A} does.)
_SHARMORY_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd -P)/$(basename "${BASH_SOURCE[0]}")"

# Detect OS once so functions can branch cheaply
_sharmory_os() {
    case "$(uname)" in
        Darwin) echo "macos" ;;
        Linux)  echo "linux" ;;
        *)      echo "unknown" ;;
    esac
}

# Print a standardized "missing dependency" message and return failure
_sharmory_need() {
    if ! command -v "$1" &>/dev/null; then
        echo "⚠️  '$1' is required for this command. Install it and try again."
        return 1
    fi
}

