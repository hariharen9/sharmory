#########################################################################
# 10. PRODUCTIVITY & MISC
#########################################################################

# Append a timestamped note to today's markdown notes file (~/notes/YYYY-MM-DD.md)
# Subcommands: note <text>          append a note
#              note today           print today's note file
#              note list            list all note files
#              note search <text>   grep across all note files
# Usage: note <text|today|list|search <text>>
note() {
    local dir="$HOME/notes"
    mkdir -p "$dir"
    case "$1" in
        list)
            ls -1t "$dir"/*.md 2>/dev/null || echo "No note files yet."
            ;;
        today)
            local file="$dir/$(date +%Y-%m-%d).md"
            if [[ -f "$file" ]]; then
                cat "$file"
            else
                echo "No notes for today yet."
            fi
            ;;
        search)
            shift
            if [[ -z "$1" ]]; then
                echo "Usage: note search <text>"
                return 1
            fi
            grep -rn --color=always "$*" "$dir"/*.md 2>/dev/null \
                || echo "No matches for: $*"
            ;;
        "")
            echo "Usage: note <text>          — append a note"
            echo "       note today           — show today's notes"
            echo "       note list            — list all note files"
            echo "       note search <text>   — search across all notes"
            return 1
            ;;
        *)
            local file="$dir/$(date +%Y-%m-%d).md"
            echo "- $(date +%H:%M) $*" >> "$file"
            echo "Saved to $file"
            ;;
    esac
}

# Pretty-print a JSON file
# Usage: jsonpp <file>
jsonpp() {
    _sharmory_need jq || return 1
    jq . "$1"
}

# Load variables from a .env-style file into the current shell session
# Usage: envload [file]  (defaults to .env)
envload() {
    local file=${1:-.env}
    if [ ! -f "$file" ]; then
        echo "No such file: $file"
        return 1
    fi
    set -a
    source "$file"
    set +a
    echo "Loaded $(grep -cE '^[A-Za-z_][A-Za-z0-9_]*=' "$file") vars from $file"
}

# Find files by name (fuzzy substring match) or search file contents for text
# Usage:
#   ffind -f <filename>   # find files by name
#   ffind <text>          # search file contents for text (excludes common junk dirs/binaries)
ffind() {
    if [[ "$1" == "-f" ]]; then
        shift
        if [[ -z "$1" ]]; then
            echo "Usage: ffind -f <filename>"
            return 1
        fi
        find . -iname "*$1*" 2>/dev/null
    else
        if [[ -z "$1" ]]; then
            echo "Usage:"
            echo "  ffind -f <filename>   # Find files"
            echo "  ffind <text>          # Find text in files"
            return 1
        fi
        grep -RIn \
            --color=always \
            --binary-files=without-match \
            --exclude-dir={.git,node_modules,venv,.venv,__pycache__,dist,build} \
            --exclude='*.pyc' --exclude='*.o' --exclude='*.so' --exclude='*.class' \
            --exclude='*.zip' --exclude='*.tar' --exclude='*.gz' \
            --exclude='*.png' --exclude='*.jpg' --exclude='*.jpeg' --exclude='*.gif' --exclude='*.pdf' \
            "$1" .
    fi
}

# Append a timestamped entry to ~/todo.md; list or mark entries done
# Usage: todo [text]
#        todo done <pattern>   — mark matching open items as done ([ ] → [x])
todo() {
    local file="$HOME/todo.md"
    local dir
    dir=$(dirname "$file")
    mkdir -p "$dir"

    case "$1" in
        done)
            shift
            if [[ -z "$1" ]]; then
                echo "Usage: todo done <pattern>"
                return 1
            fi
            if [[ ! -f "$file" ]]; then
                echo "No todo file yet."
                return 1
            fi
            local pattern="$*"
            # Replace first matching unchecked line in-place
            local matched=0
            local tmp
            tmp=$(mktemp)
            while IFS= read -r line; do
                if [[ $matched -eq 0 && "$line" == "- [ ] "*"$pattern"* ]]; then
                    # Use sed for literal substitution — Zsh glob treats [ ] as char class
                    printf '%s\n' "$line" | sed 's/^- \[ \]/- [x]/' >> "$tmp"
                    matched=1
                else
                    printf '%s\n' "$line" >> "$tmp"
                fi
            done < "$file"
            mv "$tmp" "$file"
            if [[ $matched -eq 1 ]]; then
                echo "Marked done: $pattern"
            else
                echo "No open todo matched: $pattern"
            fi
            ;;
        "")
            if [[ -f "$file" ]]; then
                cat "$file"
            else
                echo "No todo file yet. Run: todo <text>"
            fi
            ;;
        *)
            [[ ! -f "$file" ]] && printf '# Todos\n\n' > "$file"
            echo "- [ ] $(date +%Y-%m-%d\ %H:%M) $*" >> "$file"
            echo "Added: $*"
            ;;
    esac
}

# Scaffold a new project directory with README.md, .gitignore, and .env.example
# Templates: go, node, python (default: bare)
# Usage: mkproject <name> [template]
mkproject() {
    if [[ -z "$1" ]]; then
        echo "Usage: mkproject <name> [go|node|python]"
        return 1
    fi
    local name=$1
    local template=${2:-bare}
    if [[ -d "$name" ]]; then
        echo "Directory '$name' already exists."
        return 1
    fi
    mkdir -p "$name"
    cd "$name" || return 1

    # README
    printf "# %s\n\n> Add project description here.\n\n## Getting Started\n\n## License\n\nMIT\n" "$name" > README.md

    # .env.example
    printf "# Copy this file to .env and fill in your values\n\nAPP_ENV=development\nLOG_LEVEL=info\n" > .env.example

    # template-specific setup
    case "$template" in
        go)
            printf "*.out\n*.test\nvendor/\n" > .gitignore
            printf "*.log\n.env\n" >> .gitignore
            go mod init "$name" 2>/dev/null
            cat > main.go <<'GOEOF'
package main

import "fmt"

func main() {
	fmt.Println("Hello from ${name}!")
}
GOEOF
            ;;
        node)
            printf "node_modules/\ndist/\n.env\n*.log\n" > .gitignore
            cat > package.json <<PKGEOF
{
  "name": "${name}",
  "version": "0.1.0",
  "description": "",
  "main": "index.js",
  "scripts": {
    "start": "node index.js"
  }
}
PKGEOF
            printf "console.log('Hello from ${name}!');\n" > index.js
            ;;
        python)
            printf "venv/\n__pycache__/\n*.pyc\n.env\n*.egg-info/\ndist/\nbuild/\n" > .gitignore
            printf "# %s\n\nrequirements:\n" "$name" > requirements.txt
            cat > main.py <<'PYEOF'
def main():
    print("Hello!")

if __name__ == "__main__":
    main()
PYEOF
            ;;
        bare)
            printf ".env\n*.log\n" > .gitignore
            ;;
        *)
            echo "Unknown template '$template'. Using bare."
            printf ".env\n*.log\n" > .gitignore
            ;;
    esac

    git init -q
    git add -A
    git commit -q -m "Initial commit ($template)"
    echo "✅ Project '$name' created with template '$template'"
    echo "   $(pwd)"
}

# Convert between Unix epoch and human-readable datetime (both directions)
# Usage: epoch          → prints current epoch and datetime
#        epoch <epoch>  → epoch to human
#        epoch <date>   → human to epoch  (e.g. "2024-01-15 12:00:00")
epoch() {
    if [[ -z "$1" ]]; then
        local now
        now=$(date +%s)
        printf "Epoch   : %s\nHuman   : %s\n" "$now" "$(date -r "$now" '+%Y-%m-%d %H:%M:%S %Z' 2>/dev/null || date -d "@$now" '+%Y-%m-%d %H:%M:%S %Z' 2>/dev/null)"
        return 0
    fi
    # Detect if arg is all digits → epoch to human, else human to epoch
    if [[ "$1" =~ ^[0-9]+$ ]]; then
        date -r "$1" '+%Y-%m-%d %H:%M:%S %Z' 2>/dev/null || \
        date -d "@$1" '+%Y-%m-%d %H:%M:%S %Z' 2>/dev/null
    else
        date -j -f "%Y-%m-%d %H:%M:%S" "$1" "+%s" 2>/dev/null || \
        date -d "$1" "+%s" 2>/dev/null
    fi
}

# Semantically diff two JSON files by normalising with jq before diffing
# Usage: diffjson <file-a> <file-b>
diffjson() {
    if [[ -z "$1" || -z "$2" ]]; then
        echo "Usage: diffjson <file-a> <file-b>"
        return 1
    fi
    _sharmory_need jq || return 1
    if [[ ! -f "$1" ]]; then echo "Not found: $1"; return 1; fi
    if [[ ! -f "$2" ]]; then echo "Not found: $2"; return 1; fi
    diff <(jq -S . "$1") <(jq -S . "$2")
}

# Run a command up to N times, retrying on failure with exponential backoff
# Usage: retry <max-attempts> <command> [args...]
retry() {
    if [[ -z "$1" || -z "$2" ]]; then
        echo "Usage: retry <max-attempts> <command> [args...]"
        return 1
    fi
    local max=$1
    shift
    local attempt=1
    local wait=1
    while true; do
        if "$@"; then
            [[ $attempt -gt 1 ]] && echo "✅ Succeeded on attempt $attempt."
            return 0
        fi
        if (( attempt >= max )); then
            printf "❌ Command failed after %d attempt(s): %s\n" "$max" "$*"
            return 1
        fi
        printf "⚠️  Attempt %d/%d failed. Retrying in %ds...\n" "$attempt" "$max" "$wait"
        sleep "$wait"
        wait=$(( wait * 2 ))
        (( attempt++ ))
    done
}

# Look up a command's usage examples via tldr (falls back to `man`)
# Usage: cheat <command>
cheat() {
    if [ -z "$1" ]; then
        echo "Usage: cheat <command>"
        return 1
    fi
    if command -v tldr &>/dev/null; then
        tldr "$1"
    else
        man "$1"
    fi
}

# Quick command-line calculator
# Usage: calc "2 + 2 * 3"
calc() {
    if [ -z "$1" ]; then
        echo "Usage: calc <expression>"
        return 1
    fi
    python3 -c "import sys; print(eval(sys.argv[1]))" "$1"
}

# Generate a QR code for text/URL and display it in the terminal
# Usage: qr <text>
qr() {
    if [ -z "$1" ]; then
        echo "Usage: qr <text>"
        return 1
    fi
    curl -s "https://qrenco.de/$1"
}

# Fuzzy-search shell history and paste the selection onto the command line
# Requires fzf. Bind to a key or call manually.
# Usage: hist
hist() {
    _sharmory_need fzf || return 1
    local selected
    selected=$(fc -l 1 | fzf --tac --no-sort --prompt="history> " | sed 's/^ *[0-9]* *//')
    if [[ -n "$selected" ]]; then
        # Zsh's `print -z` stuffs the command onto the next prompt line for
        # editing. Bash has no direct equivalent outside of a `bind -x`
        # keybinding widget. If hist is invoked from such a binding (where
        # READLINE_LINE is set by readline), we stuff the line buffer the
        # same way; otherwise we fall back to pushing it onto history (so a
        # single Up-arrow recalls it) and echoing it for visibility.
        if [[ -n "${READLINE_LINE+x}" ]]; then
            READLINE_LINE="$selected"
            READLINE_POINT=${#READLINE_LINE}
        else
            history -s "$selected"
            echo "$selected"
        fi
    fi
}

# Apply a user-defined project template from ~/.sharmory/templates/<name>/
# Copies all files from the template into a new directory named <project>
# Usage: mktemplate <template-name> <project-name>
mktemplate() {
    if [[ -z "$1" || -z "$2" ]]; then
        echo "Usage: mktemplate <template-name> <project-name>"
        local tdir="$HOME/.sharmory/templates"
        if [[ -d "$tdir" ]]; then
            echo "Available templates:"
            ls -1 "$tdir" 2>/dev/null | sed 's/^/  /'
        else
            echo "No templates found. Create one at ~/.sharmory/templates/<name>/"
        fi
        return 1
    fi
    local tdir="$HOME/.sharmory/templates/$1"
    if [[ ! -d "$tdir" ]]; then
        echo "Template not found: $tdir"
        return 1
    fi
    if [[ -d "$2" ]]; then
        echo "Directory '$2' already exists."
        return 1
    fi
    cp -r "$tdir" "$2"
    cd "$2"
    echo "✅ Project '$2' created from template '$1'"
    echo "   $(pwd)"
}

# Load a named env profile from ~/.sharmory/envprofiles/<name>.env
# Usage: envswitch <profile-name>   (omit to list available profiles)
envswitch() {
    local pdir="$HOME/.sharmory/envprofiles"
    if [[ -z "$1" ]]; then
        echo "Available env profiles:"
        ls -1 "$pdir"/*.env 2>/dev/null | xargs -n1 basename | sed 's/\.env$//' | sed 's/^/  /' \
            || echo "  (none — create files in ~/.sharmory/envprofiles/)"
        return 0
    fi
    local profile="$pdir/$1.env"
    if [[ ! -f "$profile" ]]; then
        echo "Profile not found: $profile"
        return 1
    fi
    set -a
    source "$profile"
    set +a
    echo "Loaded env profile '$1' from $profile"
}

# List all listening ports; flag any bound to 0.0.0.0 / :: (exposed outside localhost)
openports() {
    local os
    os=$(_sharmory_os)
    printf "%-8s %-10s %-25s %-20s %s\n" "Proto" "Port" "Process" "PID" "Exposure"
    printf "%-8s %-10s %-25s %-20s %s\n" "-----" "----" "-------" "---" "--------"
    if [[ "$os" == "macos" ]]; then
        lsof -iTCP -iUDP -sTCP:LISTEN -P -n 2>/dev/null | awk 'NR>1 {
            split($9,a,":")
            addr = a[1]; port = a[length(a)]
            exposure = (addr == "*" || addr == "0.0.0.0" || addr == "::") ? "⚠️  EXPOSED" : "localhost"
            printf "%-8s %-10s %-25s %-20s %s\n", $8, port, $1, $2, exposure
        }'
    else
        ss -tulnp 2>/dev/null | awk 'NR>1 {
            split($5,a,":")
            port = a[length(a)]
            addr = a[1]
            exposure = (addr == "0.0.0.0" || addr == "::") ? "EXPOSED" : "localhost"
            split($7,p,"\"")
            printf "%-8s %-10s %-25s %s\n", $1, port, (p[2]?p[2]:$7), exposure
        }' | sort -k2 -n
    fi
}

# Run a quick internet speed test via speedtest-cli, fast-cli, or curl fallback
# Usage: speed
speed() {
    if command -v speedtest-cli &>/dev/null; then
        speedtest-cli --simple
    elif command -v speedtest &>/dev/null; then
        speedtest
    elif command -v fast &>/dev/null; then
        fast
    else
        echo "No speed test tool found."
        echo "Install one of:"
        echo "  pip install speedtest-cli   → speedtest-cli"
        echo "  npm install -g fast-cli     → fast"
        echo "  brew install speedtest-cli  → speedtest-cli"
        echo ""
        echo "Falling back to a rough curl download benchmark..."
        local url="https://speed.cloudflare.com/__down?bytes=10000000"
        local start end elapsed
        start=$(date +%s%N 2>/dev/null || python3 -c 'import time; print(int(time.time()*1e9))')
        curl -fsSL -o /dev/null "$url" 2>/dev/null
        end=$(date +%s%N 2>/dev/null || python3 -c 'import time; print(int(time.time()*1e9))')
        elapsed=$(( (end - start) / 1000000 ))
        if (( elapsed > 0 )); then
            printf "Download ~10 MB in %d ms → ~%.1f Mbps (rough estimate)\n" \
                "$elapsed" "$(awk -v e="$elapsed" 'BEGIN {printf "%.1f", (10*8*1000)/e}')"
        else
            echo "Could not measure speed."
        fi
    fi
}

# Copy your SSH public key to a remote host's authorized_keys
# Usage: sshcopy <user@host> [identity-file]
sshcopy() {
    if [[ -z "$1" ]]; then
        echo "Usage: sshcopy <user@host> [identity-file]"
        return 1
    fi
    local target=$1
    local identity=${2:-}
    if command -v ssh-copy-id &>/dev/null; then
        if [[ -n "$identity" ]]; then
            ssh-copy-id -i "$identity" "$target"
        else
            ssh-copy-id "$target"
        fi
        return $?
    fi
    local pubkey_file
    if [[ -n "$identity" ]]; then
        pubkey_file="${identity%.pub}.pub"
        [[ ! -f "$pubkey_file" ]] && pubkey_file="$identity"
    else
        pubkey_file=$(ls ~/.ssh/*.pub 2>/dev/null | head -1)
    fi
    if [[ -z "$pubkey_file" || ! -f "$pubkey_file" ]]; then
        echo "No public key found. Generate one with: genssh <name>"
        return 1
    fi
    echo "Copying $pubkey_file to $target..."
    cat "$pubkey_file" | ssh "$target" \
        "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
    echo "Key copied. Try: ssh $target"
}

# List user-defined aliases in a clean, aligned table
# Usage: alias-list [pattern]
alias-list() {
    local pattern=${1:-}
    local -a entries
    local name value line
    while IFS= read -r line; do
        line=${line#alias }
        name=${line%%=*}
        value=${line#*=}
        value=${value#\'}; value=${value%\'}
        value=${value#\"}; value=${value%\"}
        entries+=("$name|$value")
    done < <(alias 2>/dev/null | grep -v '^alias _' | sort)

    if [[ ${#entries[@]} -eq 0 ]]; then
        echo "No aliases defined."
        return 0
    fi

    local max_len=0
    local entry n
    for entry in "${entries[@]}"; do
        n=${entry%%|*}
        [[ ${#n} -gt $max_len ]] && max_len=${#n}
    done

    printf "  %-*s  %s\n" "$max_len" "ALIAS" "COMMAND"
    printf "  %-*s  %s\n" "$max_len" "$(printf '%*s' "$max_len" '' | tr ' ' '-')" "-------"
    for entry in "${entries[@]}"; do
        name=${entry%%|*}
        value=${entry#*|}
        [[ -n "$pattern" && "$name" != *"$pattern"* && "$value" != *"$pattern"* ]] && continue
        printf "  %-*s  %s\n" "$max_len" "$name" "$value"
    done
}


# Pretty-print a CSV file as an aligned terminal table
# Usage: csvview <file.csv>
csvview() {
    if [[ -z "$1" ]]; then
        echo "Usage: csvview <file.csv>"
        return 1
    fi
    if [[ ! -f "$1" ]]; then
        echo "File not found: $1"
        return 1
    fi
    if command -v python3 &>/dev/null; then
        python3 -c "
import csv, sys
with open(sys.argv[1], newline='', encoding='utf-8') as f:
    rows = list(csv.reader(f))
if not rows:
    sys.exit(0)
widths = [max(len(r[i]) if i < len(r) else 0 for r in rows) for i in range(max(len(r) for r in rows))]
for idx, r in enumerate(rows):
    print('  '.join((r[i] if i < len(r) else '').ljust(widths[i]) for i in range(len(widths))))
    if idx == 0:
        print('  '.join('-' * w for w in widths))
" "$1"
    else
        column -t -s, "$1"
    fi
}

# Convert a JSON file to YAML
# Usage: json2yaml <file.json>
json2yaml() {
    if [[ -z "$1" ]]; then
        echo "Usage: json2yaml <file.json>"
        return 1
    fi
    if [[ ! -f "$1" ]]; then
        echo "File not found: $1"
        return 1
    fi
    if command -v yq &>/dev/null; then
        yq -P "$1"
    else
        _sharmory_need python3 || return 1
        python3 -c "
import json, sys
data = json.load(open(sys.argv[1], encoding='utf-8'))
try:
    import yaml
    print(yaml.safe_dump(data, sort_keys=False, default_flow_style=False), end='')
except ImportError:
    def emit(obj, indent=0):
        pad = '  ' * indent
        if isinstance(obj, dict):
            for k, v in obj.items():
                if isinstance(v, (dict, list)) and v:
                    print(f'{pad}{k}:')
                    emit(v, indent + 1)
                else:
                    print(f'{pad}{k}: {json.dumps(v)}')
        elif isinstance(obj, list):
            for item in obj:
                if isinstance(item, (dict, list)):
                    print(f'{pad}-')
                    emit(item, indent + 1)
                else:
                    print(f'{pad}- {json.dumps(item)}')
        else:
            print(f'{pad}{json.dumps(obj)}')
    emit(data)
" "$1"
    fi
}

# Convert a YAML file to JSON
# Usage: yaml2json <file.yaml>
yaml2json() {
    if [[ -z "$1" ]]; then
        echo "Usage: yaml2json <file.yaml>"
        return 1
    fi
    if [[ ! -f "$1" ]]; then
        echo "File not found: $1"
        return 1
    fi
    if command -v yq &>/dev/null; then
        yq -o=json "$1"
    else
        _sharmory_need python3 || return 1
        python3 -c "
import json, sys
try:
    import yaml
except ImportError:
    print('Requires yq or PyYAML (pip install pyyaml).', file=sys.stderr)
    sys.exit(1)
with open(sys.argv[1], encoding='utf-8') as f:
    print(json.dumps(yaml.safe_load(f), indent=2))
" "$1"
    fi
}
