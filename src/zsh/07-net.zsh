#########################################################################
# 7. NETWORKING & APIs
#########################################################################


# Print your public-facing IP address
myip() {
    curl -s ifconfig.me
    echo
}

# Print your local network IP address
localip() {
    if [[ "$(_sharmory_os)" == "macos" ]]; then
        ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null
    else
        hostname -I 2>/dev/null | awk '{print $1}'
    fi
}

# Find and kill whatever process is listening on the given port(s)
# Tries a normal kill first, then force-kills if it doesn't exit
# Usage: killport <port> [port ...]
killport() {
    if [[ $# -eq 0 ]]; then
        echo "Usage: killport <port> [port ...]"
        return 1
    fi
    for PORT in "$@"; do
        local PID
        PID=$(lsof -t -i :"$PORT")
        if [[ -z "$PID" ]]; then
            echo "❌ Nothing is listening on port $PORT."
            continue
        fi
        echo "🔄 Found process (PID: $PID) using port $PORT."
        echo "⏳ Terminating..."
        kill "$PID"
        sleep 0.5
        if ps -p "$PID" >/dev/null 2>&1; then
            echo "⚠️ Process didn't exit cleanly. Force killing..."
            kill -9 "$PID"
        fi
        echo "✅ Port $PORT is now free."
        echo
    done
}

# Show which process is listening on a given TCP port
# Usage: portwho <port>
portwho() {
    if [ -z "$1" ]; then
        echo "Usage: portwho <port>"
        return 1
    fi
    lsof -i :"$1" -sTCP:LISTEN -P -n | awk 'NR==1 || NR==2 {print}'
}

# Check a domain's TLS certificate expiry date and days remaining
# Usage: certcheck <domain>
certcheck() {
    if [ -z "$1" ]; then
        echo "Usage: certcheck <domain>"
        return 1
    fi
    local expiry
    expiry=$(echo | openssl s_client -servername "$1" -connect "$1":443 2>/dev/null | \
        openssl x509 -noout -enddate | cut -d= -f2)
    echo "Expires: $expiry"
    local expiry_epoch now_epoch days_left
    expiry_epoch=$(date -j -f "%b %d %T %Y %Z" "$expiry" +%s 2>/dev/null || date -d "$expiry" +%s)
    now_epoch=$(date +%s)
    days_left=$(( (expiry_epoch - now_epoch) / 86400 ))
    echo "Days remaining: $days_left"
}

# Look up A, CNAME, and MX records for a domain
# Usage: dnscheck <domain>
dnscheck() {
    if [ -z "$1" ]; then
        echo "Usage: dnscheck <domain>"
        return 1
    fi
    echo "A records:"
    dig +short A "$1"
    printf '\nCNAME:\n'
    dig +short CNAME "$1"
    printf '\nMX records:\n'
    dig +short MX "$1"
}

# Fetch just the HTTP status code for a URL and describe what it means
# Usage: httpstatus <url>
httpstatus() {
    if [ -z "$1" ]; then
        echo "Usage: httpstatus <url>"
        return 1
    fi
    local code msg
    code=$(curl -o /dev/null -s -w "%{http_code}" "$1")
    case "$code" in
        2*) msg="OK" ;;
        3*) msg="Redirect" ;;
        401|403) msg="Auth/permission issue" ;;
        404) msg="Not found" ;;
        5*) msg="Server error" ;;
        *) msg="Unknown" ;;
    esac
    echo "$code — $msg"
}

# Hit a URL with curl, pretty-print JSON response, and show timing/status
# Usage: apihit <url> [curl-args...]
apihit() {
    if [ -z "$1" ]; then
        echo "Usage: apihit <url> [curl-args...]"
        return 1
    fi
    local url=$1
    shift
    curl -s -w "\n\n⏱  %{time_total}s | status: %{http_code}\n" "$url" "$@" | \
        (command -v jq &>/dev/null && jq . 2>/dev/null || cat)
}

# Flush the local DNS cache (macOS or Linux)
flushdns() {
    if [[ "$(_sharmory_os)" == "macos" ]]; then
        sudo dscacheutil -flushcache
        sudo killall -HUP mDNSResponder
    else
        sudo systemd-resolve --flush-caches 2>/dev/null || \
        sudo /etc/init.d/nscd restart 2>/dev/null
    fi
    echo "DNS cache flushed."
}

# Show weather for a location via wttr.in (defaults to your current location if blank)
# Usage: weather [location]
weather() {
    curl -s wttr.in/"$1"
}

# Quick TCP reachability check on host:port
# Usage: tcpcheck <host> <port>
tcpcheck() {
    if [ -z "$1" ] || [ -z "$2" ]; then
        echo "Usage: tcpcheck <host> <port>"
        return 1
    fi
    (echo >/dev/tcp/"$1"/"$2") &>/dev/null && echo "✅ $1:$2 is reachable" || echo "❌ $1:$2 is not reachable"
}

# Shorten a URL using is.gd
# Usage: shorten <url>
shorten() {
    if [ -z "$1" ]; then
        echo "Usage: shorten <url>"
        return 1
    fi
    curl -s "https://is.gd/create.php?format=simple&url=$1"
    echo
}

# Show the full TLS certificate chain for a domain, with expiry dates per cert
# Usage: tlscheck <domain>
tlscheck() {
    if [[ -z "$1" ]]; then
        echo "Usage: tlscheck <domain>"
        return 1
    fi
    echo | openssl s_client -servername "$1" -connect "$1":443 -showcerts 2>/dev/null \
        | awk '/-----BEGIN CERTIFICATE-----/,/-----END CERTIFICATE-----/' \
        | while IFS= read -r line; do
            printf '%s\n' "$line"
            if [[ "$line" == "-----END CERTIFICATE-----" ]]; then
                printf '%s\n' "$(cat)"
            fi
          done 2>/dev/null
    # Simpler summary: subject + expiry for each cert in the chain
    echo | openssl s_client -servername "$1" -connect "$1":443 -showcerts 2>/dev/null \
        | grep -E "(subject|issuer|notAfter)" \
        | sed 's/^ */  /'
}

# Scan a range of TCP ports on a host using pure /dev/tcp (no nmap required)
# Usage: portscan <host> <start-port> [end-port]
portscan() {
    if [[ -z "$1" || -z "$2" ]]; then
        echo "Usage: portscan <host> <start-port> [end-port]"
        return 1
    fi
    local host=$1 start=$2 end=${3:-$2}
    echo "Scanning $host ports $start–$end …"
    local port
    for (( port = start; port <= end; port++ )); do
        if (echo >/dev/tcp/"$host"/"$port") 2>/dev/null; then
            printf "  ✅ %d open\n" "$port"
        fi
    done
    echo "Done."
}

# Look up an IP address's geolocation and ASN via ipinfo.io (curl, no key needed)
# Usage: ipinfo [ip]   (omit ip for your own public IP)
ipinfo() {
    local target=${1:-}
    curl -s "https://ipinfo.io/${target}" | \
        (command -v jq &>/dev/null && jq . || cat)
    echo
}

# Send 5 pings to a host and print a clean summary of RTT and packet loss
# Usage: pingcheck <host>
pingcheck() {
    if [[ -z "$1" ]]; then
        echo "Usage: pingcheck <host>"
        return 1
    fi
    local host=$1
    echo "Pinging $host (5 packets)..."
    local os
    os=$(_sharmory_os)
    if [[ "$os" == "macos" ]]; then
        ping -c 5 "$host"
    else
        ping -c 5 -W 2 "$host"
    fi
}

# List all Host entries from ~/.ssh/config
sshconfig() {
    local cfg="$HOME/.ssh/config"
    if [[ ! -f "$cfg" ]]; then
        echo "No ~/.ssh/config found."
        return 1
    fi
    awk '/^[Hh]ost /{
        host=$2
        alias=""
        hostname=""
        user=""
        port=""
    }
    /^[[:space:]]+HostName /{hostname=$2}
    /^[[:space:]]+User /{user=$2}
    /^[[:space:]]+Port /{port=$2}
    /^[[:space:]]+IdentityFile /{alias=$2}
    /^[Hh]ost /{
        if (host && hostname)
            printf "  %-20s → %s%s%s\n", host, (user?user"@":""), hostname, (port?":"port:"")
    }
    END {
        if (host && hostname)
            printf "  %-20s → %s%s%s\n", host, (user?user"@":""), hostname, (port?":"port:"")
    }' "$cfg"
}

# Show full HTTP response headers for a URL
# Usage: headers <url>
headers() {
    if [[ -z "$1" ]]; then
        echo "Usage: headers <url>"
        return 1
    fi
    curl -sI "$1"
}

# Toggle http_proxy / https_proxy / no_proxy env vars on/off
# Usage: proxy on [host:port]  |  proxy off  |  proxy status
proxy() {
    local action=${1:-status}
    case "$action" in
        on)
            local addr=${2:-"http://127.0.0.1:8080"}
            export http_proxy="$addr"
            export https_proxy="$addr"
            export HTTP_PROXY="$addr"
            export HTTPS_PROXY="$addr"
            export no_proxy="localhost,127.0.0.1,::1"
            export NO_PROXY="$no_proxy"
            echo "Proxy ON → $addr"
            ;;
        off)
            unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY no_proxy NO_PROXY
            echo "Proxy OFF."
            ;;
        status)
            echo "http_proxy  = ${http_proxy:-<not set>}"
            echo "https_proxy = ${https_proxy:-<not set>}"
            ;;
        *)
            echo "Usage: proxy <on [host:port]|off|status>"
            return 1
            ;;
    esac
}


# Sync a local or remote directory with rsync -avz --progress
# Usage: syncdir <src> <dest>
syncdir() {
    if [[ -z "$1" || -z "$2" ]]; then
        echo "Usage: syncdir <src> <dest>"
        return 1
    fi
    _sharmory_need rsync || return 1
    rsync -avz --progress "$1" "$2"
}

# Copy a file or directory to a remote host via scp
# Usage: scpup <local-path> <user@host:remote-path>
scpup() {
    if [[ -z "$1" || -z "$2" ]]; then
        echo "Usage: scpup <local-path> <user@host:remote-path>"
        return 1
    fi
    _sharmory_need scp || return 1
    if [[ -d "$1" ]]; then
        scp -r "$1" "$2"
    else
        scp "$1" "$2"
    fi
}

# Subnet / CIDR calculator (network, broadcast, netmask, usable range, hosts)
# Usage: cidr <ip/prefix>
cidr() {
    if [[ -z "$1" ]]; then
        echo "Usage: cidr <ip/prefix>  (e.g. 192.168.1.0/24)"
        return 1
    fi
    _sharmory_need python3 || return 1
    python3 -c "
import ipaddress, sys
try:
    net = ipaddress.ip_network(sys.argv[1], strict=False)
except ValueError as e:
    print(f'Invalid CIDR: {e}')
    sys.exit(1)
print(f'Network   : {net.network_address}/{net.prefixlen}')
if net.version == 4:
    print(f'Netmask   : {net.netmask}')
    print(f'Broadcast : {net.broadcast_address}')
    hosts = list(net.hosts()) if net.num_addresses <= 65536 else None
    if net.prefixlen <= 30:
        first = net.network_address + 1
        last = net.broadcast_address - 1
        print(f'Usable    : {first} - {last} ({net.num_addresses - 2} hosts)')
    else:
        print(f'Addresses : {net.num_addresses}')
else:
    print(f'Addresses : {net.num_addresses}')
" "$1"
}

# Compare DNS A record propagation across Cloudflare (1.1.1.1), Google (8.8.8.8), and Quad9 (9.9.9.9)
# Usage: dnsprop <domain>
dnsprop() {
    if [[ -z "$1" ]]; then
        echo "Usage: dnsprop <domain>"
        return 1
    fi
    _sharmory_need dig || return 1
    local domain="$1" resolver res
    for resolver in 1.1.1.1 8.8.8.8 9.9.9.9; do
        res=$(dig +short @"$resolver" "$domain" A 2>/dev/null | tr '\n' ' ' | sed 's/ $//')
        printf "%-10s -> %s\n" "$resolver" "${res:-(no A record)}"
    done
}

# Open a quick SSH local port-forward tunnel
# Usage: sshtunnel <local-port> <user@host> <remote-port>
sshtunnel() {
    if [[ -z "$1" || -z "$2" || -z "$3" ]]; then
        echo "Usage: sshtunnel <local-port> <user@host> <remote-port>"
        return 1
    fi
    _sharmory_need ssh || return 1
    echo "Tunneling localhost:$1 -> $2 (127.0.0.1:$3) [Ctrl+C to stop]..."
    ssh -N -L "${1}:127.0.0.1:${3}" "$2"
}
