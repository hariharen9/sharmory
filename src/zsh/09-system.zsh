#########################################################################
# 9. SYSTEM & PROCESS
#########################################################################

# Show current physical memory usage
mem() {
    if [[ "$(_sharmory_os)" == "macos" ]]; then
        top -l 1 | grep PhysMem
    else
        free -h
    fi
}

# Show a snapshot of current CPU/process activity
cpu() {
    if [[ "$(_sharmory_os)" == "macos" ]]; then
        top -l 1 | head -15
    else
        top -bn1 | head -15
    fi
}

# Show the process tree for a given PID
# Usage: pidtree <pid>
pidtree() {
    if [ -z "$1" ]; then
        echo "Usage: pidtree <pid>"
        return 1
    fi
    if command -v pstree &>/dev/null; then
        pstree -p "$1"
    else
        ps -o pid,ppid,command -A | awk -v pid="$1" '$2 == pid || $1 == pid { print }'
    fi
}

# Interactively pick a process via fzf and kill it
fkill() {
    _sharmory_need fzf || return 1
    local pid
    pid=$(ps -eo pid,comm,args | sed 1d | fzf | awk '{print $1}')
    [ -z "$pid" ] && return 0
    kill -9 "$pid" && echo "Killed PID $pid"
}

# Print the current date and time (YYYY-MM-DD HH:MM:SS)
now() {
    date "+%Y-%m-%d %H:%M:%S"
}

# Simple countdown timer with a notification/beep when done
# Usage: timer <seconds> [label]
timer() {
    if [ -z "$1" ]; then
        echo "Usage: timer <seconds> [label]"
        return 1
    fi
    local secs=$1 label=${2:-Timer}
    while [ $secs -gt 0 ]; do
        printf "\r%s: %02d:%02d " "$label" $((secs/60)) $((secs%60))
        sleep 1
        secs=$((secs-1))
    done
    printf "\r%s: done!            \n" "$label"
    command -v afplay &>/dev/null && afplay /System/Library/Sounds/Glass.aiff 2>/dev/null
    echo -e "\a"
}

# Show disk usage interactively via ncdu, fallback to a df + du summary
diskusage() {
    if command -v ncdu &>/dev/null; then
        ncdu "${1:-.}"
    else
        echo "=== Filesystem usage ==="
        df -h
        echo ""
        echo "=== Largest directories under ${1:-.} ==="
        du -sh "${1:-.}"/*/ 2>/dev/null | sort -rh | head -20
    fi
}

# Diff two .env files: show added, removed, and changed key=value pairs
# Usage: envdiff <file1> <file2>
envdiff() {
    if [[ -z "$1" || -z "$2" ]]; then
        echo "Usage: envdiff <file1> <file2>"
        return 1
    fi
    if [[ ! -f "$1" ]]; then echo "Not found: $1"; return 1; fi
    if [[ ! -f "$2" ]]; then echo "Not found: $2"; return 1; fi

    # Parse KEY=value into associative arrays
    local -A a b
    while IFS= read -r line; do
        [[ -z "$line" || "$line" == \#* ]] && continue
        [[ "$line" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] || continue
        a[${line%%=*}]="${line#*=}"
    done < "$1"
    while IFS= read -r line; do
        [[ -z "$line" || "$line" == \#* ]] && continue
        [[ "$line" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] || continue
        b[${line%%=*}]="${line#*=}"
    done < "$2"

    local changed=0
    # Keys removed in file2
    for k in "${(@k)a}"; do
        if [[ -z "${b[$k]+_}" ]]; then
            printf "  \033[31m- %s=%s\033[0m\n" "$k" "${a[$k]}"
            (( changed++ ))
        elif [[ "${a[$k]}" != "${b[$k]}" ]]; then
            printf "  \033[33m~ %s: %s → %s\033[0m\n" "$k" "${a[$k]}" "${b[$k]}"
            (( changed++ ))
        fi
    done
    # Keys added in file2
    for k in "${(@k)b}"; do
        if [[ -z "${a[$k]+_}" ]]; then
            printf "  \033[32m+ %s=%s\033[0m\n" "$k" "${b[$k]}"
            (( changed++ ))
        fi
    done

    if [[ $changed -eq 0 ]]; then
        echo "  No differences found."
    else
        printf "  %d difference(s) between %s and %s\n" "$changed" "$1" "$2"
    fi
}

# List all listening TCP/UDP ports with the owning process name and PID
ports() {
    local os
    os=$(_sharmory_os)
    if [[ "$os" == "macos" ]]; then
        printf "%-8s %-10s %-25s %s\n" "Proto" "Port" "Process" "PID"
        printf "%-8s %-10s %-25s %s\n" "-----" "----" "-------" "---"
        lsof -iTCP -iUDP -sTCP:LISTEN -P -n 2>/dev/null | awk 'NR>1 {
            split($9,a,":")
            printf "%-8s %-10s %-25s %s\n", $8, a[length(a)], $1, $2
        }'
    else
        ss -tulnp 2>/dev/null | awk 'NR>1 {
            split($5,a,":")
            split($7,p,"\"")
            printf "%-8s %-10s %-25s\n", $1, a[length(a)], (p[2]?p[2]:$7)
        }' | sort -k2 -n
    fi
}

# Print a single-screen system summary: OS, CPU, RAM, disk, uptime, load
sysinfo() {
    local os
    os=$(_sharmory_os)
    echo "╔═══════════════════════════════════════╗"
    echo "║           System Information          ║"
    echo "╚═══════════════════════════════════════╝"

    if [[ "$os" == "macos" ]]; then
        printf "  OS       : %s\n" "$(sw_vers -productName) $(sw_vers -productVersion)"
        printf "  Kernel   : %s\n" "$(uname -r)"
        printf "  CPU      : %s\n" "$(sysctl -n machdep.cpu.brand_string 2>/dev/null)"
        printf "  Cores    : %s physical / %s logical\n" \
            "$(sysctl -n hw.physicalcpu 2>/dev/null)" \
            "$(sysctl -n hw.logicalcpu 2>/dev/null)"
        local mem_bytes
        mem_bytes=$(sysctl -n hw.memsize 2>/dev/null)
        printf "  RAM      : %.1f GB total\n" "$(echo "scale=1; $mem_bytes/1073741824" | bc 2>/dev/null || echo '?')"
        printf "  Uptime   : %s\n" "$(uptime | sed 's/.*up /up /' | cut -d, -f1-2)"
        printf "  Load     : %s\n" "$(uptime | awk -F'load averages:' '{print $2}')"
    else
        printf "  OS       : %s\n" "$(uname -o 2>/dev/null || uname -s) $(uname -r)"
        printf "  Distro   : %s\n" "$(grep PRETTY_NAME /etc/os-release 2>/dev/null | cut -d= -f2 | tr -d '"')"
        printf "  CPU      : %s\n" "$(grep 'model name' /proc/cpuinfo 2>/dev/null | head -1 | cut -d: -f2 | xargs)"
        printf "  Cores    : %s\n" "$(nproc 2>/dev/null)"
        local mem_total mem_avail
        mem_total=$(grep MemTotal /proc/meminfo 2>/dev/null | awk '{print $2}')
        mem_avail=$(grep MemAvailable /proc/meminfo 2>/dev/null | awk '{print $2}')
        printf "  RAM      : %s MB total / %s MB available\n" \
            "$(( mem_total / 1024 ))" "$(( mem_avail / 1024 ))"
        printf "  Uptime   : %s\n" "$(uptime -p 2>/dev/null || uptime)"
        printf "  Load     : %s\n" "$(cat /proc/loadavg 2>/dev/null | awk '{print $1, $2, $3}')"
    fi

    echo ""
    printf "  Disk usage:\n"
    df -h 2>/dev/null | awk 'NR==1 || /\/$/ || /home/ {printf "    %s\n", $0}'
}

# Live CPU load monitor — refreshes every second until Ctrl-C
# Usage: cpuwatch [interval-seconds]
cpuwatch() {
    local interval=${1:-1}
    local os
    os=$(_sharmory_os)
    echo "CPU load monitor (Ctrl-C to stop) — refresh every ${interval}s"
    echo ""
    while true; do
        if [[ "$os" == "macos" ]]; then
            local load
            load=$(sysctl -n vm.loadavg 2>/dev/null | awk '{print $2, $3, $4}')
            local cpu_pct
            cpu_pct=$(top -l 2 -n 0 | grep "CPU usage" | tail -1 | \
                awk '{printf "%.0f", $3+$5}' 2>/dev/null)
            printf "\r  Load avg: %-20s  CPU busy: %s%%   " "$load" "${cpu_pct:-?}"
        else
            local load
            load=$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null)
            local cpu_idle
            cpu_idle=$(top -bn2 | grep '%Cpu' | tail -1 | \
                awk '{for(i=1;i<=NF;i++) if($i~/id,/) print $(i-1)}' 2>/dev/null)
            local cpu_pct
            if [[ -n "$cpu_idle" ]]; then
                cpu_pct=$(awk -v idle="$cpu_idle" 'BEGIN {printf "%.0f", 100-idle}')
            else
                cpu_pct="?"
            fi
            printf "\r  Load avg: %-20s  CPU busy: %s%%   " "$load" "$cpu_pct"
        fi
        sleep "$interval"
    done
}

# Live memory usage monitor — refreshes every second until Ctrl-C
# Usage: memwatch [interval-seconds]
memwatch() {
    local interval=${1:-1}
    local os
    os=$(_sharmory_os)
    echo "Memory monitor (Ctrl-C to stop) — refresh every ${interval}s"
    echo ""
    while true; do
        if [[ "$os" == "macos" ]]; then
            local mem_pressure
            mem_pressure=$(memory_pressure 2>/dev/null | grep "System memory pressure" | \
                awk '{print $NF}' || echo "?")
            local stats
            stats=$(vm_stat 2>/dev/null | awk '
                /Pages free/       { free=$3 }
                /Pages active/     { active=$3 }
                /Pages inactive/   { inactive=$3 }
                /Pages wired down/ { wired=$4 }
                END {
                    page=4096
                    total=(free+active+inactive+wired)*page
                    used=(active+wired)*page
                    printf "used %.1f GB / total %.1f GB", used/1073741824, total/1073741824
                }
            ')
            printf "\r  %-45s  pressure: %s   " "$stats" "$mem_pressure"
        else
            local mem_info
            mem_info=$(awk '
                /MemTotal/     { total=$2 }
                /MemAvailable/ { avail=$2 }
                END {
                    used=total-avail
                    printf "used %d MB / total %d MB (%.0f%%)",
                        used/1024, total/1024, (used/total)*100
                }
            ' /proc/meminfo 2>/dev/null)
            printf "\r  %-50s   " "$mem_info"
        fi
        sleep "$interval"
    done
}


# Check status of a system service (systemctl on Linux, launchctl on macOS)
# Usage: svcstatus <service>
svcstatus() {
    if [[ -z "$1" ]]; then
        echo "Usage: svcstatus <service>"
        return 1
    fi
    local os; os=$(_sharmory_os)
    if [[ "$os" == "linux" ]]; then
        _sharmory_need systemctl || return 1
        systemctl status "$1" --no-pager
    elif [[ "$os" == "macos" ]]; then
        launchctl list | grep -i "$1" || echo "Service '$1' not found in launchctl."
    else
        echo "Unsupported OS for svcstatus."
        return 1
    fi
}

# Restart a system service (systemctl on Linux, launchctl on macOS)
# Usage: svcrestart <service>
svcrestart() {
    if [[ -z "$1" ]]; then
        echo "Usage: svcrestart <service>"
        return 1
    fi
    local os; os=$(_sharmory_os)
    if [[ "$os" == "linux" ]]; then
        _sharmory_need systemctl || return 1
        sudo systemctl restart "$1"
    elif [[ "$os" == "macos" ]]; then
        if command -v brew &>/dev/null; then
            brew services restart "$1"
        else
            echo "Use 'launchctl kickstart' or 'brew services restart $1'."
            return 1
        fi
    else
        echo "Unsupported OS for svcrestart."
        return 1
    fi
}

# Follow logs for a system service (journalctl on Linux, log stream on macOS)
# Usage: jlogs <service>
jlogs() {
    if [[ -z "$1" ]]; then
        echo "Usage: jlogs <service>"
        return 1
    fi
    local os; os=$(_sharmory_os)
    if [[ "$os" == "linux" ]]; then
        _sharmory_need journalctl || return 1
        journalctl -u "$1" -f
    elif [[ "$os" == "macos" ]]; then
        log stream --predicate "process == \"$1\"" --style compact
    else
        echo "Unsupported OS for jlogs."
        return 1
    fi
}
