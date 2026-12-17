#########################################################################
# 1. NAVIGATION & FILES
#########################################################################

# Make a directory and cd into it in one step
# Usage: mkcd <dir>
mkcd() {
    if [ -z "$1" ]; then
        echo "Usage: mkcd <dir>"
        return 1
    fi
    mkdir -p "$1" && cd "$1"
}

# Go up N directory levels (default 1)
# Usage: up [n]
up() {
    local n=${1:-1}
    local target=""
    for _ in $(seq 1 "$n"); do target="../$target"; done
    cd "$target" || return 1
}

# Beautiful directory listing (Windows Explorer style) using eza
# Icons, git status, long format, sorted by most recently modified
lsd() {
    _sharmory_need eza || { ls -la "$@"; return; }
    eza \
        --icons \
        --group-directories-first \
        --long \
        --header \
        --git \
        --time-style=long-iso \
        --sort=modified \
        --reverse \
        --color=always \
        "$@"
}

# Interactively cd into a subdirectory picked via fzf
fcd() {
    _sharmory_need fzf || return 1
    local dir
    dir=$(find . -type d -not -path '*/.git*' 2>/dev/null | fzf --prompt="cd> ")
    [ -n "$dir" ] && cd "$dir"
}

# Fuzzy-search file contents and open the picked match in $EDITOR
ftext() {
    _sharmory_need fzf || return 1
    local line file
    line=$(grep -RIn --binary-files=without-match --exclude-dir={.git,node_modules,.venv,venv,dist,build} "" . 2>/dev/null | fzf)
    [ -z "$line" ] && return 0
    file=$(echo "$line" | cut -d: -f1)
    ${EDITOR:-vim} "$file"
}

# See permissions of a file, broken down by owner/group/other
# Usage: permsof <file>
permsof() {
    if [ -z "$1" ]; then
        echo "Usage: permsof <file>"
        return 1
    fi
    local p
    p=$(stat -f "%Sp" "$1" 2>/dev/null || stat -c "%A" "$1" 2>/dev/null)
    if [ -z "$p" ]; then
        echo "Could not read permissions for: $1"
        return 1
    fi
    echo "📄 $1"
    echo "   raw: $p"
    echo ""
    _sharmory_describe_seg() {
        local label=$1 seg=$2 r w x
        [ "${seg:0:1}" = "r" ] && r="read" || r="-"
        [ "${seg:1:1}" = "w" ] && w="write" || w="-"
        [ "${seg:2:1}" = "x" ] && x="execute" || x="-"
        printf "   %-6s %-8s %-8s %-8s\n" "$label" "$r" "$w" "$x"
    }
    _sharmory_describe_seg "Owner" "${p:1:3}"
    _sharmory_describe_seg "Group" "${p:4:3}"
    _sharmory_describe_seg "Other" "${p:7:3}"
}

# Auto-extract common archive formats based on file extension
# Usage: extract <archive-file>
extract() {
    if [ -f "$1" ]; then
        case "$1" in
            *.tar.bz2) tar xjf "$1" ;;
            *.tar.gz)  tar xzf "$1" ;;
            *.tar.xz)  tar xJf "$1" ;;
            *.tar)     tar xf "$1"  ;;
            *.tbz2)    tar xjf "$1" ;;
            *.tgz)     tar xzf "$1" ;;
            *.zip)     unzip "$1"   ;;
            *.rar)     unrar x "$1" ;;
            *.7z)      7z x "$1"    ;;
            *.gz)      gunzip "$1"  ;;
            *) echo "Unknown archive." ;;
        esac
    else
        echo "File not found: $1"
    fi
}

# Compress a file or directory into an archive
# Usage: compress <name.tar.gz|name.zip> <file-or-dir>
compress() {
    if [ -z "$1" ] || [ -z "$2" ]; then
        echo "Usage: compress <output.tar.gz|output.zip> <file-or-dir>"
        return 1
    fi
    case "$1" in
        *.tar.gz|*.tgz) tar czf "$1" "$2" ;;
        *.tar.bz2)      tar cjf "$1" "$2" ;;
        *.zip)          zip -r "$1" "$2"  ;;
        *) echo "Unsupported output extension. Use .tar.gz, .tar.bz2, or .zip" ;;
    esac
}

# Show disk usage of everything in the current directory, sorted by size
duh() {
    du -sh -- * | sort -h
}

# Show sizes of subdirectories in a path, sorted largest first
# Usage: sizeof [path]
sizeof() {
    local dir=${1:-.}
    du -sh "$dir"/*/ 2>/dev/null | sort -rh
}

# Find files above a given size (default 100M) under a directory
# Usage: findbig [size] [dir]
findbig() {
    local size=${1:-100M}
    local dir=${2:-.}
    find "$dir" -type f -size +"$size" -exec du -sh {} \; 2>/dev/null | sort -rh
}

# Find and optionally remove empty directories under a path
# Usage: emptydirs [dir]
emptydirs() {
    local dir=${1:-.}
    local found
    found=$(find "$dir" -type d -empty 2>/dev/null)
    if [ -z "$found" ]; then
        echo "No empty directories found."
        return 0
    fi
    echo "$found"
    # Skip the prompt when stdin is not a terminal (CI/pipes) — just list, never delete
    if [[ ! -t 0 ]]; then
        return 0
    fi
    read -r -p "Delete these empty directories? (y/N) " confirm
    if [[ "$confirm" == "y" ]]; then
        echo "$found" | xargs -I{} rmdir "{}"
    fi
    return 0
}

# Find duplicate files (by MD5 hash) within a directory
# Usage: dupfind [dir]
dupfind() {
    local dir=${1:-.}
    local hash_cmd="md5sum"
    command -v md5 &>/dev/null && hash_cmd="md5 -r"
    find "$dir" -type f -exec $hash_cmd {} \; 2>/dev/null | \
        sort | \
        awk '{
            hash=$1; $1=""; file=$0
            if (hash in seen) {
                print seen[hash]
                print file
                print "---"
            } else {
                seen[hash]=file
            }
        }'
}

# Create a timestamped backup copy of a file
# Usage: bak <file>
bak() {
    if [ -z "$1" ]; then
        echo "Usage: bak <file>"
        return 1
    fi
    cp "$1" "$1.$(date +%Y%m%d-%H%M%S).bak"
}

# Copy the current working directory path to the clipboard (cross-platform)
cwd() {
    local os
    os=$(_sharmory_os)
    if [[ "$os" == "macos" ]]; then
        pwd | pbcopy
    elif command -v xclip &>/dev/null; then
        pwd | xclip -selection clipboard
    elif command -v wl-copy &>/dev/null; then
        pwd | wl-copy
    else
        echo "No clipboard tool found."
        pwd
        return 1
    fi
    pwd
    echo "Copied."
}

# Copy a file's contents to the clipboard (cross-platform)
# Usage: clipcopy <file>
clipcopy() {
    if [ -z "$1" ] || [ ! -f "$1" ]; then
        echo "Usage: clipcopy <file>"
        return 1
    fi
    local os
    os=$(_sharmory_os)
    if [[ "$os" == "macos" ]]; then
        pbcopy < "$1"
    elif command -v xclip &>/dev/null; then
        xclip -selection clipboard < "$1"
    elif command -v wl-copy &>/dev/null; then
        wl-copy < "$1"
    else
        echo "No clipboard tool found."
        return 1
    fi
    echo "Copied contents of $1"
}

# Copy stdin (or a file) to the clipboard — works with pipes: echo foo | clip
# Usage: clip [file]   or   some-command | clip
clip() {
    local os
    os=$(_sharmory_os)
    local _clip_cmd
    if [[ "$os" == "macos" ]]; then
        _clip_cmd="pbcopy"
    elif command -v xclip &>/dev/null; then
        _clip_cmd="xclip -selection clipboard"
    elif command -v wl-copy &>/dev/null; then
        _clip_cmd="wl-copy"
    else
        echo "No clipboard tool found."
        return 1
    fi
    if [[ -n "$1" ]]; then
        if [[ ! -f "$1" ]]; then
            echo "File not found: $1"
            return 1
        fi
        eval "$_clip_cmd" < "$1"
        echo "Copied: $1"
    else
        eval "$_clip_cmd"
        echo "Copied from stdin."
    fi
}

# Watch a file or directory and re-run a command whenever it changes
# Usage: watchrun <path> -- <command>
watchrun() {
    if [ -z "$1" ]; then
        echo "Usage: watchrun <path> -- <command...>"
        return 1
    fi
    local watch_target=$1
    shift
    [[ "$1" == "--" ]] && shift
    if command -v entr &>/dev/null; then
        find "$watch_target" -type f | entr -c "$@"
    elif command -v fswatch &>/dev/null; then
        fswatch -o "$watch_target" | while read -r; do clear; "$@"; done
    else
        echo "Install 'entr' or 'fswatch' to use watchrun."
        return 1
    fi
}

# Recursive tree listing; uses `tree` if installed, else pretty-prints via find
# Usage: treelist [dir] [depth]
treelist() {
    local dir=${1:-.}
    local depth=${2:-}
    if command -v tree &>/dev/null; then
        if [[ -n "$depth" ]]; then
            tree -L "$depth" --dirsfirst -C "$dir"
        else
            tree --dirsfirst -C "$dir"
        fi
    else
        # Pure Bash fallback — no external tools needed
        local dir_trimmed="${dir%%/}"
        local base_depth
        base_depth=$(printf '%s' "$dir_trimmed" | tr -cd '/' | wc -c)
        find "$dir" -not -path '*/.git*' 2>/dev/null | sort | while IFS= read -r p; do
            local slash_count
            slash_count=$(printf '%s' "$p" | tr -cd '/' | wc -c)
            local depth=$(( slash_count - base_depth ))
            local pad
            pad=$(printf '%*s' $(( depth * 4 )) '')
            printf '%s%s\n' "$pad" "$(basename "$p")"
        done
    fi
}

# Show the N most recently modified files in the current directory tree
# Usage: recent [n]
recent() {
    local n=${1:-10}
    # macOS stat: -f '%m %N' per-file; Linux find: -printf '%T@ %p\n'
    if find . -maxdepth 0 -printf '' 2>/dev/null; then
        # GNU find available (Linux)
        find . -type f -not -path '*/.git*' -printf '%T@ %p\n' 2>/dev/null \
            | sort -rn | head -n "$n" | awk '{print $2}'
    else
        # macOS: use stat per file, avoid xargs batch form
        find . -type f -not -path '*/.git*' 2>/dev/null \
            | while IFS= read -r f; do
                stat -f '%m %N' "$f" 2>/dev/null
              done \
            | sort -rn | head -n "$n" | awk '{print $2}'
    fi
}

# Atomically swap two filenames using a temp file
# Usage: swap <file-a> <file-b>
swap() {
    if [[ -z "$1" || -z "$2" ]]; then
        echo "Usage: swap <file-a> <file-b>"
        return 1
    fi
    if [[ ! -e "$1" ]]; then echo "Not found: $1"; return 1; fi
    if [[ ! -e "$2" ]]; then echo "Not found: $2"; return 1; fi
    local tmp
    tmp=$(mktemp "${1}.XXXXXXXX.swaptmp")
    mv -- "$1" "$tmp"
    mv -- "$2" "$1"
    mv -- "$tmp" "$2"
    echo "Swapped: $1 ↔ $2"
}

# Move a file to the system trash instead of deleting it permanently
# Usage: trash <file-or-dir>
trash() {
    if [[ -z "$1" ]]; then
        echo "Usage: trash <file-or-dir>"
        return 1
    fi
    if [[ ! -e "$1" ]]; then
        echo "Not found: $1"
        return 1
    fi
    local os
    os=$(_sharmory_os)
    if [[ "$os" == "macos" ]]; then
        local trash_dir="$HOME/.Trash"
        mkdir -p "$trash_dir"
        local dest="$trash_dir/$(basename "$1")"
        # Avoid collisions in the Trash by appending a timestamp if needed
        [[ -e "$dest" ]] && dest="${dest}.$(date +%s)"
        mv -- "$1" "$dest"
    else
        local trash_dir="${XDG_DATA_HOME:-$HOME/.local/share}/Trash/files"
        mkdir -p "$trash_dir"
        local dest="$trash_dir/$(basename "$1")"
        [[ -e "$dest" ]] && dest="${dest}.$(date +%s)"
        mv -- "$1" "$dest"
    fi
    echo "Trashed: $1"
}

# List files modified within a given time window
# Accepts human units: s(econds), m(inutes), h(ours), d(ays), w(eeks), mo(nths), y(ears)
# Usage: lst <duration>   e.g. lst 2h  lst 30m  lst 1d  lst 1w  lst 6mo  lst 1y
lst() {
    if [[ -z "$1" ]]; then
        echo "Usage: lst <duration>   e.g. lst 2h  lst 30m  lst 1d  lst 1w  lst 6mo  lst 1y"
        return 1
    fi
    local input="$1"
    local num unit seconds
    # Parse number and unit — support "mo" (months) and single-letter units
    if [[ "$input" =~ ^([0-9]+)(mo)$ ]]; then
        num="${BASH_REMATCH[1]}"
        unit="mo"
    elif [[ "$input" =~ ^([0-9]+)([smhdwy])$ ]]; then
        num="${BASH_REMATCH[1]}"
        unit="${BASH_REMATCH[2]}"
    else
        echo "lst: unrecognised duration '$input'. Use e.g. 30s, 10m, 2h, 3d, 1w, 6mo, 1y"
        return 1
    fi
    case "$unit" in
        s)  seconds=$(( num )) ;;
        m)  seconds=$(( num * 60 )) ;;
        h)  seconds=$(( num * 3600 )) ;;
        d)  seconds=$(( num * 86400 )) ;;
        w)  seconds=$(( num * 604800 )) ;;
        mo) seconds=$(( num * 2592000 )) ;;
        y)  seconds=$(( num * 31536000 )) ;;
    esac
    local cutoff=$(( $(date +%s) - seconds ))
    # GNU find (Linux) supports -printf; macOS find does not
    if find . -maxdepth 0 -printf '' 2>/dev/null; then
        find . -type f -not -path '*/.git*' -printf '%T@ %p\n' 2>/dev/null \
            | awk -v cut="$cutoff" '$1 >= cut {print $2}' \
            | sort
    else
        # macOS: use stat to get mtime per file
        find . -type f -not -path '*/.git*' 2>/dev/null \
            | while IFS= read -r f; do
                mtime=$(stat -f '%m' "$f" 2>/dev/null)
                [[ -n "$mtime" && "$mtime" -ge "$cutoff" ]] && echo "$f"
              done \
            | sort
    fi
}

# Print file contents with line numbers
# Usage: catn <file>
catn() {
    if [[ -z "$1" ]]; then
        echo "Usage: catn <file>"
        return 1
    fi
    if [[ ! -f "$1" ]]; then
        echo "File not found: $1"
        return 1
    fi
    nl -ba "$1" 2>/dev/null || cat -n "$1" 2>/dev/null || awk '{print NR, $0}' "$1"
}

