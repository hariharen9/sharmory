#!/usr/bin/env zsh
#
# Sharmory — a collection of dev-focused zsh functions
# Source this file from your .zshrc:
#   [[ -f ~/.sharmory/functions.zsh ]] && source ~/.sharmory/functions.zsh
#
# The guard above ensures that if this file has any load-time error,
# it never aborts .zshrc mid-execution (protecting your PATH and plugins).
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
typeset -g SHARMORY_VERSION="{{SHARMORY_VERSION}}"

# Path of this file so sharmory-bench can source a clean copy
typeset -g _SHARMORY_FILE="${${(%):-%x}:A}"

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

