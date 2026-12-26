#########################################################################
# 13. ORCHESTRATOR — HUD, catalog, doctor
# Registry fields (caret-delimited): category^name^description^usage^deps
#########################################################################

{{SHARMORY_REGISTRY}}

_sharmory_parse_row() {
    local row=$1
    _sh_cat=${row%%^*}
    local rest=${row#*^}
    _sh_name=${rest%%^*}
    rest=${rest#*^}
    _sh_desc=${rest%%^*}
    rest=${rest#*^}
    _sh_usage=${rest%%^*}
    _sh_deps=${rest#*^}
}

_sharmory_registry_lookup() {
    local want=$1 row
    for row in "${_SHARMORY_REGISTRY[@]}"; do
        _sharmory_parse_row "$row"
        if [[ "$_sh_name" == "$want" ]]; then
            return 0
        fi
    done
    return 1
}

_sharmory_registry_check() {
    local row missing=0
    for row in "${_SHARMORY_REGISTRY[@]}"; do
        _sharmory_parse_row "$row"
        if ! typeset -f "$_sh_name" >/dev/null; then
            echo "missing function: $_sh_name"
            missing=1
        fi
    done
    return $missing
}

_sharmory_self_usage() {
    cat <<'EOF'
Usage: sharmory [list|search|help|run|doctor|setup|bench] [args]

  sharmory                    Interactive HUD (fzf, or a numbered menu)
  sharmory list [category]    List commands
  sharmory search <keyword>   Search commands by name or description
  sharmory help [name]        Explain a command (or this orchestrator)
  sharmory run <name> [args]  Run a catalogued command
  sharmory doctor             Environment health check
  sharmory setup              Install optional CLI tools (fzf, jq, eza, tldr)
  sharmory bench [n]          Source-time benchmark (default 10 runs)

Categories: files git docker k8s go node python net security system prod jenkins gitlab aws terraform ruby java db dev react cron api env ai meta
EOF
}

_sharmory_list() {
    local filter=${1:-}
    local row printed=0
    printf "%-10s %-22s %s\n" "CATEGORY" "NAME" "DESCRIPTION"
    printf "%-10s %-22s %s\n" "--------" "----" "-----------"
    for row in "${_SHARMORY_REGISTRY[@]}"; do
        _sharmory_parse_row "$row"
        if [[ -n "$filter" && "$_sh_cat" != "$filter" ]]; then
            continue
        fi
        printf "%-10s %-22s %s\n" "$_sh_cat" "$_sh_name" "$_sh_desc"
        printed=1
    done
    if [[ $printed -eq 0 ]]; then
        echo "No commands in category: $filter"
        return 1
    fi
}

_sharmory_search() {
    local query=${1:-}
    if [[ -z "$query" ]]; then
        echo "Usage: sharmory search <keyword>"
        return 1
    fi
    local q="${query,,}"
    local row printed=0
    for row in "${_SHARMORY_REGISTRY[@]}"; do
        _sharmory_parse_row "$row"
        if [[ "${_sh_name,,}" == *"$q"* || "${_sh_desc,,}" == *"$q"* || "${_sh_cat,,}" == *"$q"* ]]; then
            if [[ $printed -eq 0 ]]; then
                printf "%-10s %-22s %s\n" "CATEGORY" "NAME" "DESCRIPTION"
                printf "%-10s %-22s %s\n" "--------" "----" "-----------"
            fi
            printf "%-10s %-22s %s\n" "$_sh_cat" "$_sh_name" "$_sh_desc"
            printed=1
        fi
    done
    if [[ $printed -eq 0 ]]; then
        echo "No commands matching: $query"
        return 1
    fi
}

_sharmory_help() {
    local name=$1
    if [[ -z "$name" || "$name" == "sharmory" ]]; then
        _sharmory_self_usage
        return 0
    fi
    if ! _sharmory_registry_lookup "$name"; then
        echo "Unknown command: $name"
        echo "Try: sharmory list"
        return 1
    fi
    echo "$_sh_name  ($_sh_cat)"
    echo "  $_sh_desc"
    echo "  Usage: $_sh_usage"
    if [[ -n "$_sh_deps" ]]; then
        echo "  Optional: $_sh_deps"
    fi
}

_sharmory_run() {
    local name=$1
    shift || true
    if [[ -z "$name" ]]; then
        echo "Usage: sharmory run <name> [args...]"
        return 1
    fi
    case "$name" in
        sharmory)
            _sharmory_self_usage
            return 0
            ;;
        sharmory-doctor|doctor)
            sharmory-doctor
            return $?
            ;;
        sharmory-setup|setup)
            sharmory-setup
            return $?
            ;;
        sharmory-bench|bench)
            sharmory-bench "$@"
            return $?
            ;;
    esac
    if ! _sharmory_registry_lookup "$name"; then
        echo "Unknown command: $name"
        return 1
    fi
    if ! typeset -f "$name" >/dev/null; then
        echo "Not defined in this shell: $name"
        return 1
    fi
    "$name" "$@"
}

_sharmory_needs_args() {
    [[ "$1" == *'<'* ]]
}

_sharmory_prompt_and_run() {
    local name=$1
    if [[ "$name" == "sharmory" ]]; then
        _sharmory_self_usage
        return 0
    fi
    if [[ "$name" == "sharmory-doctor" || "$name" == "doctor" ]]; then
        sharmory-doctor
        return $?
    fi
    if [[ "$name" == "sharmory-setup" || "$name" == "setup" ]]; then
        sharmory-setup
        return $?
    fi
    if [[ "$name" == "sharmory-bench" || "$name" == "bench" ]]; then
        sharmory-bench
        return $?
    fi
    if ! _sharmory_registry_lookup "$name"; then
        echo "Unknown command: $name"
        return 1
    fi
    echo ""
    _sharmory_help "$name"
    local line=""
    if _sharmory_needs_args "$_sh_usage"; then
        echo -n "args (empty cancels): "
        IFS= read -r line || true
        if [[ -z "$line" ]]; then
            echo "Cancelled."
            return 0
        fi
        # shellcheck disable=SC2086
        _sharmory_run "$name" $line
    else
        _sharmory_run "$name"
    fi
}

_sharmory_hud_fzf() {
    local selection name
    while true; do
        selection=$(
            for row in "${_SHARMORY_REGISTRY[@]}"; do
                _sharmory_parse_row "$row"
                printf '%s\t%s\t%s\t%s\t%s\n' "$_sh_cat" "$_sh_name" "$_sh_desc" "$_sh_usage" "${_sh_deps:-none}"
            done | fzf \
                --delimiter=$'\t' \
                --with-nth=1,2,3 \
                --prompt='sharmory> ' \
                --header='Enter to run, Esc to quit' \
                --preview='printf "Usage: %s\nOptional: %s\n" {4} {5}' \
                --preview-window=down,3:wrap
        ) || return 0
        [[ -z "$selection" ]] && return 0
        name=$(printf '%s' "$selection" | cut -d$'\t' -f2)
        _sharmory_prompt_and_run "$name"
        echo ""
    done
}

_sharmory_print_numbered() {
    local row i=1
    printf "  %3s  %-10s %-22s %s\n" "#" "CATEGORY" "NAME" "DESCRIPTION"
    for row in "${_SHARMORY_REGISTRY[@]}"; do
        _sharmory_parse_row "$row"
        printf "  %3d  %-10s %-22s %s\n" "$i" "$_sh_cat" "$_sh_name" "$_sh_desc"
        (( i++ )) || true
    done
}

_sharmory_hud_menu() {
    local names=() line cmd rest idx row
    echo "Sharmory HUD  (no fzf — numbered menu)"
    echo "Commands: list [cat] | help <name> | <number> | <name> | doctor | setup | bench | q"
    echo ""
    _sharmory_print_numbered
    for row in "${_SHARMORY_REGISTRY[@]}"; do
        _sharmory_parse_row "$row"
        names+=("$_sh_name")
    done
    while true; do
        echo -n "sharmory> "
        IFS= read -r line || return 0
        line=${line## }
        line=${line%% }
        [[ -z "$line" ]] && continue
        cmd=${line%% *}
        rest=${line#"$cmd"}
        rest=${rest## }
        case "$cmd" in
            q|quit|exit) return 0 ;;
            doctor) sharmory-doctor ;;
            setup) sharmory-setup ;;
            bench) sharmory-bench $rest ;;
            list) _sharmory_list "$rest" ;;
            help)
                if [[ -n "$rest" ]]; then
                    _sharmory_help "$rest"
                else
                    _sharmory_self_usage
                fi
                ;;
            *)
                if [[ "$cmd" =~ ^[0-9]+$ ]]; then
                    idx=$cmd
                    if (( idx < 1 || idx > ${#names[@]} )); then
                        echo "No command numbered $idx"
                        continue
                    fi
                    # Bash arrays are 0-indexed (Zsh's are 1-indexed), so
                    # shift the 1-based menu number down by one.
                    _sharmory_prompt_and_run "${names[$((idx - 1))]}"
                else
                    _sharmory_prompt_and_run "$cmd"
                fi
                ;;
        esac
        echo ""
    done
}

_sharmory_hud() {
    if command -v fzf &>/dev/null; then
        _sharmory_hud_fzf
    else
        _sharmory_hud_menu
    fi
}

_sharmory_hint() {
    case "$1" in
        fzf) echo "brew install fzf  |  apt install fzf  |  winget install fzf" ;;
        jq) echo "brew install jq  |  apt install jq  |  winget install jqlang.jq" ;;
        eza) echo "brew install eza  |  apt install eza  |  winget install eza-community.eza" ;;
        tldr) echo "brew install tldr  |  npm install -g tldr  |  winget install tldr" ;;
        entr) echo "brew install entr  |  apt install entr" ;;
        fswatch) echo "brew install fswatch" ;;
        python3|python) echo "brew install python  |  apt install python3  |  winget install Python.Python.3.12" ;;
        go) echo "brew install go  |  apt install golang  |  winget install GoLang.Go" ;;
        node) echo "brew install node  |  apt install nodejs  |  winget install OpenJS.NodeJS" ;;
        openssl) echo "brew install openssl  |  apt install openssl" ;;
        *) echo "install $1 via your package manager" ;;
    esac
}

_sharmory_doctor_line() {
    printf "  [%s] %-12s %s\n" "$1" "$2" "$3"
}

# Environment health check. Exit 1 only if Sharmory itself is not loaded.
sharmory-doctor() {
    local ok=0 warn=0 miss=0
    echo "Sharmory doctor"
    echo ""

    if typeset -f sharmory >/dev/null; then
        _sharmory_doctor_line "ok" "Sharmory" "loaded"
        ok=$(( ok + 1 ))
    else
        _sharmory_doctor_line "miss" "Sharmory" "not sourced"
        miss=$(( miss + 1 ))
    fi

    local install_path="${HOME}/.sharmory/functions.bash"
    if [[ -f "$install_path" ]]; then
        _sharmory_doctor_line "ok" "Install" "$install_path"
        ok=$(( ok + 1 ))
    else
        _sharmory_doctor_line "warn" "Install" "canonical path not found ($install_path)"
        warn=$(( warn + 1 ))
    fi

    # Check that functions.bash is actually sourced from ~/.bashrc
    local bashrc="$HOME/.bashrc"
    if [[ -f "$bashrc" ]] && grep -q 'sharmory' "$bashrc" 2>/dev/null; then
        _sharmory_doctor_line "ok" ".bashrc" "source line present"
        ok=$(( ok + 1 ))
    elif [[ -f "$bashrc" ]]; then
        _sharmory_doctor_line "warn" ".bashrc" "no sharmory source line found in ~/.bashrc"
        warn=$(( warn + 1 ))
    else
        _sharmory_doctor_line "warn" ".bashrc" "~/.bashrc not found"
        warn=$(( warn + 1 ))
    fi

    _sharmory_doctor_line "ok" "Shell" "bash ${BASH_VERSION:-unknown}"
    ok=$(( ok + 1 ))

    if command -v git &>/dev/null; then
        local gver gname gmail
        gver=$(git --version 2>/dev/null)
        gname=$(git config user.name 2>/dev/null)
        gmail=$(git config user.email 2>/dev/null)
        if [[ -n "$gname" && -n "$gmail" ]]; then
            _sharmory_doctor_line "ok" "Git" "$gver ($gname <$gmail>)"
            ok=$(( ok + 1 ))
        else
            _sharmory_doctor_line "warn" "Git" "$gver (user.name/email not set)"
            warn=$(( warn + 1 ))
        fi
    else
        _sharmory_doctor_line "miss" "Git" "not installed"
        miss=$(( miss + 1 ))
    fi

    local -a pubs
    # (N) in Zsh is the null-glob qualifier for a single pattern; the
    # portable Bash equivalent is toggling the nullglob shopt around the
    # expansion so a no-match glob expands to nothing instead of itself.
    shopt -s nullglob
    pubs=( "$HOME"/.ssh/*.pub )
    shopt -u nullglob
    if (( ${#pubs[@]} )); then
        _sharmory_doctor_line "ok" "SSH" "${#pubs[@]} public key(s) in ~/.ssh"
        ok=$(( ok + 1 ))
    else
        _sharmory_doctor_line "warn" "SSH" "no ~/.ssh/*.pub keys found"
        warn=$(( warn + 1 ))
    fi

    if command -v docker &>/dev/null; then
        if docker info &>/dev/null; then
            _sharmory_doctor_line "ok" "Docker" "daemon reachable"
            ok=$(( ok + 1 ))
        else
            _sharmory_doctor_line "warn" "Docker" "installed, daemon not reachable"
            warn=$(( warn + 1 ))
        fi
    else
        _sharmory_doctor_line "miss" "Docker" "not installed"
        miss=$(( miss + 1 ))
    fi

    if command -v kubectl &>/dev/null; then
        _sharmory_doctor_line "ok" "kubectl" "installed"
        ok=$(( ok + 1 ))
    else
        _sharmory_doctor_line "miss" "kubectl" "not installed"
        miss=$(( miss + 1 ))
    fi

    echo ""
    echo "Optional tools"
    local tool
    for tool in fzf jq eza tldr go node openssl; do
        if command -v "$tool" &>/dev/null; then
            _sharmory_doctor_line "ok" "$tool" "installed"
            ok=$(( ok + 1 ))
        else
            _sharmory_doctor_line "miss" "$tool" "$(_sharmory_hint "$tool")"
            miss=$(( miss + 1 ))
        fi
    done

    # Python: check presence and minimum version (3.8+)
    if command -v python3 &>/dev/null; then
        local pyver
        pyver=$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])' 2>/dev/null)
        local pymaj pymin
        pymaj=${pyver%%.*}
        pymin=${pyver#*.}
        if (( pymaj >= 3 && pymin >= 8 )); then
            _sharmory_doctor_line "ok" "python3" "v${pyver} (≥ 3.8)"
            ok=$(( ok + 1 ))
        else
            _sharmory_doctor_line "warn" "python3" "v${pyver} installed but < 3.8 required"
            warn=$(( warn + 1 ))
        fi
    else
        _sharmory_doctor_line "miss" "python3" "$(_sharmory_hint python3)"
        miss=$(( miss + 1 ))
    fi

    if command -v entr &>/dev/null; then
        _sharmory_doctor_line "ok" "entr" "installed"
        ok=$(( ok + 1 ))
    elif command -v fswatch &>/dev/null; then
        _sharmory_doctor_line "ok" "fswatch" "installed"
        ok=$(( ok + 1 ))
    else
        _sharmory_doctor_line "miss" "entr" "$(_sharmory_hint entr)  (or fswatch)"
        miss=$(( miss + 1 ))
    fi

    # Version comparison: local SHARMORY_VERSION vs latest GitHub release tag
    echo ""
    echo "Version"
    local local_ver="${SHARMORY_VERSION:-unknown}"
    _sharmory_doctor_line "ok" "Local" "v${local_ver}"
    ok=$(( ok + 1 ))
    if command -v curl &>/dev/null; then
        local latest
        latest=$(curl -sfL "https://api.github.com/repos/hariharen9/sharmory/releases/latest" \
            | grep '"tag_name"' | head -1 | sed 's/.*"tag_name": *"v*\(.*\)".*/\1/')
        if [[ -n "$latest" ]]; then
            if [[ "$local_ver" == "$latest" ]]; then
                _sharmory_doctor_line "ok" "Remote" "v${latest} — up to date ✅"
                ok=$(( ok + 1 ))
            else
                _sharmory_doctor_line "warn" "Remote" "v${latest} available (you have v${local_ver}) — run sharmory-update"
                warn=$(( warn + 1 ))
            fi
        else
            _sharmory_doctor_line "warn" "Remote" "could not fetch latest release from GitHub"
            warn=$(( warn + 1 ))
        fi
    else
        _sharmory_doctor_line "warn" "Remote" "skipped (curl not found)"
        warn=$(( warn + 1 ))
    fi

    echo ""
    printf "  %d ok  %d warn  %d miss\n" "$ok" "$warn" "$miss"
    echo ""
    if ! typeset -f sharmory >/dev/null; then
        return 1
    fi
    return 0
}

_sharmory_setup_why() {
    case "$1" in
        fzf) echo "fuzzy HUD, gswitch, gstash, fcd, kdesc, ..." ;;
        jq) echo "jsonpp, npmscripts, diffjson, Jenkins helpers" ;;
        eza) echo "richer lsd listings" ;;
        tldr) echo "cheat examples" ;;
        entr) echo "watchrun and gowatch (file watchers)" ;;
        *) echo "optional Sharmory helper" ;;
    esac
}

_sharmory_setup_install() {
    local tool=$1
    local os; os=$(_sharmory_os)
    if [[ "$os" == "macos" ]]; then
        if command -v brew &>/dev/null; then
            echo "-> brew install $tool"
            brew install "$tool"
            return $?
        fi
        echo "Homebrew is not installed. Install from https://brew.sh then re-run sharmory-setup."
        echo "  $(_sharmory_hint "$tool")"
        return 1
    fi
    if command -v brew &>/dev/null; then
        echo "-> brew install $tool"
        brew install "$tool"
        return $?
    fi
    if command -v apt-get &>/dev/null; then
        echo "-> sudo apt-get install -y $tool"
        sudo apt-get install -y "$tool"
        return $?
    fi
    if command -v dnf &>/dev/null; then
        echo "-> sudo dnf install -y $tool"
        sudo dnf install -y "$tool"
        return $?
    fi
    if command -v pacman &>/dev/null; then
        echo "-> sudo pacman -S --noconfirm $tool"
        sudo pacman -S --noconfirm "$tool"
        return $?
    fi
    echo "No supported package manager found (brew, apt, dnf, pacman)."
    echo "  $(_sharmory_hint "$tool")"
    return 1
}

# Install optional CLI enhancers (fzf, jq, eza, tldr, entr). Never installs Docker/K8s/Go/Node/Python.
sharmory-setup() {
    local tools=(fzf jq eza tldr)
    local os; os=$(_sharmory_os)
    if [[ "$os" == "macos" || "$os" == "linux" ]]; then
        tools+=(entr)
    fi

    echo "Sharmory setup"
    echo "Optional CLI tools only. Skips Docker, Kubernetes, Go, Node, and Python."
    echo ""

    local missing=() t
    for t in "${tools[@]}"; do
        if command -v "$t" &>/dev/null; then
            printf "  [ok]   %-8s %s\n" "$t" "$(_sharmory_setup_why "$t")"
        elif [[ "$t" == "entr" ]] && command -v fswatch &>/dev/null; then
            printf "  [ok]   %-8s %s\n" "fswatch" "(covers watchrun instead of entr)"
        else
            printf "  [miss] %-8s %s\n" "$t" "$(_sharmory_setup_why "$t")"
            missing+=("$t")
        fi
    done

    if (( ${#missing} == 0 )); then
        echo ""
        echo "Nothing to install."
        return 0
    fi

    if [[ ! -t 0 ]]; then
        echo ""
        echo "Not a TTY — no installs. Re-run sharmory-setup in a terminal, or:"
        for t in "${missing[@]}"; do
            echo "  $(_sharmory_hint "$t")"
        done
        return 0
    fi

    echo ""
    echo "For each missing tool: [i]nstall  [s]kip  [a] skip all remaining  [q]uit"
    local choice
    for t in "${missing[@]}"; do
        echo ""
        echo "$t — $(_sharmory_setup_why "$t")"
        echo "  hint: $(_sharmory_hint "$t")"
        echo -n "  [i/s/a/q] "
        IFS= read -r choice || return 0
        choice=${choice,,}
        case "$choice" in
            i|install|y|yes)
                _sharmory_setup_install "$t" || echo "Install of $t failed (skipped)."
                ;;
            a|all)
                echo "Skipping remaining tools."
                return 0
                ;;
            q|quit)
                echo "Stopped."
                return 0
                ;;
            s|skip|n|no|"")
                echo "Skipped $t."
                ;;
            *)
                echo "Skipped $t."
                ;;
        esac
    done
    echo ""
    echo "Done. New tools are available in new shells (or after refreshing PATH)."
}

# Time how long a clean Bash takes to source this file (not Oh-My-Bash, not your .bashrc).
# Usage: sharmory-bench [runs]
sharmory-bench() {
    local n=${1:-10}
    if ! [[ "$n" =~ ^[0-9]+$ ]] || (( n < 1 )); then
        echo "Usage: sharmory-bench [runs]"
        return 1
    fi
    local src=${_SHARMORY_FILE:-$HOME/.sharmory/functions.bash}
    if [[ ! -f "$src" ]]; then
        echo "Cannot find functions.bash at: $src"
        return 1
    fi

    echo "Sharmory bench"
    echo "  file : $src"
    echo "  runs : $n  (1 warmup discarded)"
    echo ""

    local i raw
    local -a times
    # Bash 5.0+ exposes $EPOCHREALTIME natively (no zmodload equivalent
    # needed). On older Bash (no EPOCHREALTIME) we fall back to `date +%s.%N`
    # (GNU date; BSD/macOS date lacks %N, in which case timing degrades to
    # whole-second resolution — install GNU coreutils or a modern Bash for
    # meaningful numbers).
    bash -c 'source "$0"' "$src" >/dev/null 2>&1 || true
    for (( i = 1; i <= n; i++ )); do
        raw=$(bash -c '
            src="$0"
            if [[ -n "${EPOCHREALTIME:-}" ]]; then
                s=$EPOCHREALTIME
                source "$src"
                awk -v a="$EPOCHREALTIME" -v b="$s" "BEGIN{printf \"%.3f\", (a-b)*1000}"
            else
                s=$(date +%s.%N)
                source "$src"
                e=$(date +%s.%N)
                awk -v a="$e" -v b="$s" "BEGIN{printf \"%.3f\", (a-b)*1000}"
            fi
        ' "$src" 2>/dev/null) || continue
        [[ -z "$raw" ]] && continue
        times+=("$raw")
        printf "  run %-3d %8s ms\n" "$i" "$raw"
    done

    if (( ${#times[@]} < 1 )); then
        echo "Could not spawn a clean bash to measure."
        return 1
    fi
    local min max avg
    min=$(printf '%s\n' "${times[@]}" | sort -n | head -1)
    max=$(printf '%s\n' "${times[@]}" | sort -n | tail -1)
    avg=$(printf '%s\n' "${times[@]}" | awk '{s+=$1} END {printf "%.3f", s/NR}')
    echo ""
    printf "  min  %s ms\n" "$min"
    printf "  avg  %s ms\n" "$avg"
    printf "  max  %s ms\n" "$max"
    echo ""
    echo "  Oh-My-Zsh/Bash frameworks commonly add 200-800 ms to every new tab."
    echo "  Sharmory is one sourced file — no plugin manager."
    if awk -v a="$avg" 'BEGIN { exit !(a < 5) }'; then
        echo "  Badge: sub-5ms source time on this machine."
    else
        echo "  This host averaged ${avg} ms (disk/antivirus can dominate)."
        echo "  The target is still under 5 ms on a typical Mac/Linux SSD."
    fi
}

sharmory() {
    local sub=${1:-}
    case "$sub" in
        "")
            if [[ ! -t 0 ]]; then
                _sharmory_self_usage
                echo ""
                _sharmory_list
                return 0
            fi
            _sharmory_hud
            ;;
        -h|--help|help)
            shift
            _sharmory_help "$1"
            ;;
        list)
            shift
            _sharmory_list "$1"
            ;;
        search)
            shift
            _sharmory_search "$*"
            ;;
        run)
            shift
            _sharmory_run "$@"
            ;;
        doctor)
            sharmory-doctor
            ;;
        setup)
            sharmory-setup
            ;;
        bench)
            shift
            sharmory-bench "$@"
            ;;
        *)
            echo "Unknown subcommand: $sub"
            _sharmory_self_usage
            return 1
            ;;
    esac
}

if [[ -n "${BASH_VERSION:-}" ]] && type complete &>/dev/null; then
    _sharmory_complete() {
        local cur="${COMP_WORDS[COMP_CWORD]}"
        local sub="${COMP_WORDS[1]:-}"
        if [[ $COMP_CWORD -eq 1 ]]; then
            COMPREPLY=($(compgen -W "list search help run doctor setup bench" -- "$cur"))
        elif [[ $COMP_CWORD -eq 2 ]]; then
            local row words_list=""
            if [[ "$sub" == "help" || "$sub" == "run" ]]; then
                for row in "${_SHARMORY_REGISTRY[@]}"; do
                    _sharmory_parse_row "$row"
                    words_list+=" $_sh_name"
                done
                COMPREPLY=($(compgen -W "$words_list" -- "$cur"))
            elif [[ "$sub" == "list" ]]; then
                local -A seen=()
                for row in "${_SHARMORY_REGISTRY[@]}"; do
                    _sharmory_parse_row "$row"
                    if [[ -z "${seen[$_sh_cat]+x}" ]]; then
                        seen[$_sh_cat]=1
                        words_list+=" $_sh_cat"
                    fi
                done
                COMPREPLY=($(compgen -W "$words_list" -- "$cur"))
            fi
        fi
    }
    complete -F _sharmory_complete sharmory
fi

