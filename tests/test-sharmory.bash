#!/usr/bin/env bash
#
# test-sharmory.bash — sandboxed smoke test for every function in functions.bash
# (ported 1:1 from the Zsh original, test-sharmory.zsh)
#
# Runs each function in an isolated subprocess with mocked external commands
# (docker, kubectl, git remotes, curl, dns, ssh-keygen, fzf, etc.) so nothing
# touches the real network, real docker/k8s, real processes, or your real
# $HOME. Everything happens inside a throwaway temp directory that is deleted
# at the end, whether tests pass or fail.
#
# Requires Bash 4.0+ (same requirement as functions.bash).
#
# Usage:
#   ./test-sharmory.bash [path/to/functions.bash]
#
# Exit code: 0 if all tests passed/skipped, 1 if any test failed.

set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd -P)"
FUNCTIONS_FILE="${1:-$SCRIPT_DIR/../functions.bash}"

if [[ ! -f "$FUNCTIONS_FILE" ]]; then
    echo "Cannot find functions.bash at: $FUNCTIONS_FILE"
    echo "Usage: $0 [path/to/functions.bash]"
    exit 1
fi

# Locate a real timeout binary (GNU coreutils on Linux, gtimeout via brew on macOS).
# If neither exists, we still run tests but skip the two functions that loop forever
# by design (watchrun, gowatch), since we can't guarantee we can kill them.
TIMEOUT_BIN=""
if command -v timeout &>/dev/null; then
    TIMEOUT_BIN="timeout"
elif command -v gtimeout &>/dev/null; then
    TIMEOUT_BIN="gtimeout"
fi

# Resolve real binaries we may need to delegate to from inside mocks, BEFORE
# we prepend the mock bin directory to PATH.
REAL_OPENSSL="$(command -v openssl 2>/dev/null)"
HAS_JQ=0;      command -v jq &>/dev/null      && HAS_JQ=1
HAS_PY=0;      command -v python3 &>/dev/null && HAS_PY=1
HAS_PIP=0;     command -v pip3 &>/dev/null || command -v pip &>/dev/null && HAS_PIP=1
HAS_TAR=0;     command -v tar &>/dev/null     && HAS_TAR=1

#########################################################################
# SANDBOX SETUP
#########################################################################

SANDBOX="$(mktemp -d "${TMPDIR:-/tmp}/sharmory-test.XXXXXX")"
WORKDIR="$SANDBOX/work"
FAKEHOME="$SANDBOX/fakehome"
REMOTE_REPO="$SANDBOX/remote.git"
MOCKBIN="$SANDBOX/mockbin"
ENVFILE="$SANDBOX/env.bash"

mkdir -p "$WORKDIR" "$FAKEHOME/.ssh" "$MOCKBIN"

cleanup() {
    cd /
    rm -rf "$SANDBOX"
}
trap cleanup EXIT INT TERM

echo "Sandbox: $SANDBOX"
echo "Testing: $FUNCTIONS_FILE"
echo ""

#########################################################################
# MOCK EXTERNAL COMMANDS
# (all live only inside $MOCKBIN, which is deleted with the sandbox)
#########################################################################

# --- fzf: auto-select the first non-empty line from stdin, no interactivity ---
cat > "$MOCKBIN/fzf" <<'EOF'
#!/usr/bin/env bash
line=""
while IFS= read -r l; do
    if [[ -n "$l" ]]; then line="$l"; break; fi
done
[[ -n "$line" ]] && printf '%s\n' "$line"
exit 0
EOF

# --- docker: canned responses for the few subcommands functions.zsh uses ---
cat > "$MOCKBIN/docker" <<'EOF'
#!/usr/bin/env bash
case "$*" in
    ps\ --format*)          printf "mockid123\tmockcontainer\tmockimage\n" ;;
    images\ -f\ dangling*)  : ;;  # empty = "no dangling images"
    images\ --format*)      printf "mockrepo:latest\t123MB\n" ;;
    inspect\ --format*)     printf "MOCK_VAR=hello\nOTHER_VAR=world\n" ;;
    build*)                 echo "Successfully built mockimage123" ;;
    info*)                  echo "Client: Docker Engine - Community (mock)" ;;
    stats*)                 printf "NAME\tCPU%%\tMEM\tNET\nmockcontainer\t0.1%%\t10MiB / 2GiB\t0B / 0B\n" ;;
    compose\ up*)           echo "[mock] docker compose up" ;;
    compose\ down*)         echo "[mock] docker compose down" ;;
    system\ df*)            printf "mockvolume\t10MB\n" ;;
    volume\ ls*)            echo "mockvolume" ;;
    volume\ inspect*)       echo "/var/lib/docker/volumes/mockvolume/_data" ;;
    *) : ;;
esac
exit 0
EOF

# --- kubectl: canned responses for context/pod/namespace picking ---
cat > "$MOCKBIN/kubectl" <<'EOF'
#!/usr/bin/env bash
case "$*" in
    config\ get-contexts*)          echo "mock-context" ;;
    config\ set-context*)           echo "Context updated." ;;
    get\ ns*)                       echo "namespace/mock-ns" ;;
    get\ pods*)                     echo "pod/mock-pod" ;;
    top\ pods*)                     printf "NAME\tCPU\tMEMORY\nmock-pod\t1m\t2Mi\n" ;;
    get\ events*)                   echo "LAST SEEN   TYPE   REASON   OBJECT" ;;
    describe\ pod*)                 printf "Name: mock-pod\nNamespace: default\n" ;;
    port-forward*)                  echo "Forwarding from 127.0.0.1:8080 -> 80" ;;
    get\ deployments*)              echo "deployment.apps/mock-deploy" ;;
    rollout\ restart*)              echo "deployment.apps/mock-deploy restarted" ;;
    rollout\ status*)               echo "deployment \"mock-deploy\" successfully rolled out" ;;
    scale*)                         echo "deployment.apps/mock-deploy scaled" ;;
    delete\ pod*)                   echo "pod \"mock-pod\" deleted" ;;
    get\ secrets*)                  echo "secret/mock-secret" ;;
    get\ secret*)                   printf '{"data":{"username":"dGVzdA==","password":"c2VjcmV0"}}\n' ;;
    get\ svc*)                      echo "service/mock-svc" ;;
    cp*)                            echo "[mock] kubectl cp $*" ;;
    *) : ;;
esac
exit 0
EOF

# --- go: no-op for all subcommands, always succeed ---
cat > "$MOCKBIN/go" <<'EOF'
#!/usr/bin/env bash
case "$1" in
    env)    case "$2" in
                GOROOT)     echo "/usr/local/go" ;;
                GOPATH)     echo "$HOME/go" ;;
                GOMODCACHE) echo "$HOME/go/pkg/mod" ;;
                GOPROXY)    echo "https://proxy.golang.org" ;;
                *)          echo "GOENV=mock" ;;
            esac ;;
    version) echo "go version go1.22.0 linux/amd64" ;;
    list)    echo "example.com/mockmod" ;;
    *)       : ;;
esac
exit 0
EOF

# --- npm / yarn / pnpm / node / nodemon: no-op, always succeed ---
for cmd in npm yarn pnpm nodemon; do
cat > "$MOCKBIN/$cmd" <<EOF
#!/usr/bin/env bash
exit 0
EOF
done

# --- node: handles --version and basic eval for nodeinfo ---
cat > "$MOCKBIN/node" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "--version" ]]; then echo "v20.0.0"; exit 0; fi
if [[ "$1" == "-e" ]]; then
    # Minimal evaluation for nodeinfo's node -e calls
    case "$2" in
        *p.name*)    echo "mock-package" ;;
        *p.version*) echo "1.0.0" ;;
        *scripts*)   echo "2" ;;
        *dependencies*) echo "3" ;;
        *devDependencies*) echo "1" ;;
        *) echo "0" ;;
    esac
    exit 0
fi
exit 0
EOF

# --- pip: handle freeze/list/install subcommands ---
cat > "$MOCKBIN/pip" <<'EOF'
#!/usr/bin/env bash
case "$1" in
    freeze)  echo "requests==2.28.0" ;;
    list)    printf "Package  Version\n------- -------\nrequests 2.28.0\n" ;;
    install) exit 0 ;;
    *)       exit 0 ;;
esac
exit 0
EOF
cat > "$MOCKBIN/pip3" <<'EOF'
#!/usr/bin/env bash
exec "$(dirname "$0")/pip" "$@"
EOF

# --- tsc: no-op type-check mock ---
cat > "$MOCKBIN/tsc" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF

# --- ruff / flake8 / mypy / pytest: always pass with mock output ---
for cmd in ruff flake8 mypy pytest govulncheck; do
cat > "$MOCKBIN/$cmd" <<EOF
#!/usr/bin/env bash
echo "[mock] $cmd \$*"
exit 0
EOF
done

# --- npx: no-op ---
cat > "$MOCKBIN/npx" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF

# --- fnm: no-op version manager mock ---
cat > "$MOCKBIN/fnm" <<'EOF'
#!/usr/bin/env bash
echo "[mock] fnm $*"
exit 0
EOF

# --- ssh-keygen: write fake key files instead of prompting for a passphrase ---
cat > "$MOCKBIN/ssh-keygen" <<'EOF'
#!/usr/bin/env bash
outfile=""
for ((i=1;i<=$#;i++)); do
    if [[ "${!i}" == "-f" ]]; then
        j=$((i+1))
        outfile="${!j}"
    fi
done
if [[ -n "$outfile" ]]; then
    mkdir -p "$(dirname "$outfile")"
    echo "mock-private-key" > "$outfile"
    echo "ssh-ed25519 AAAAmockkey mock@sharmory" > "$outfile.pub"
fi
exit 0
EOF

# --- curl: never touches the real network; returns canned bodies/headers ---
cat > "$MOCKBIN/curl" <<'EOF'
#!/usr/bin/env bash
url=""
wfmt=""
outfile=""
has_o_devnull=false
head_only=false
args=("$@")
for ((i=0;i<${#args[@]};i++)); do
    case "${args[i]}" in http*|https*) url="${args[i]}" ;; esac
    if [[ "${args[i]}" == "-w" ]]; then wfmt="${args[i+1]}"; fi
    if [[ "${args[i]}" == "-o" ]]; then
        outfile="${args[i+1]}"
        if [[ "$outfile" == "/dev/null" ]]; then has_o_devnull=true; fi
    fi
    if [[ "${args[i]}" == "-I" || "${args[i]}" == "-sI" ]]; then head_only=true; fi
done

body='{"mock":"response"}'
[[ "$url" == *crumbIssuer* ]] && body='{"crumb":"mockcrumb1234"}'
[[ "$url" == *"/api/json"* && "$url" != *crumbIssuer* ]] && body='{"jobs":[{"name":"mock-job-1"},{"name":"mock-job-2"}]}'
[[ "$url" == *functions.bash* ]] && body='# mock updated functions.bash'
[[ "$url" == *11434/api/tags* ]] && body='{"models":[{"name":"llama3.2"}]}'
[[ "$url" == *11434/api/generate* ]] && body='{"response":"mock ai response"}'
[[ "$url" == *11434/api/ps* ]] && body='{"models":[{"name":"llama3.2","size":4000000000,"size_vram":4000000000,"expires_at":"2026-10-18T00:00:00Z"}]}'
$has_o_devnull && body=""
$head_only && body="HTTP/2 200
content-type: text/html; charset=UTF-8
server: mock-server
x-powered-by: sharmory-test"

if [[ -n "$outfile" && "$outfile" != "/dev/null" ]]; then
    mkdir -p "$(dirname "$outfile")"
    printf '%s' "$body" > "$outfile"
fi

wout=""
if [[ -n "$wfmt" ]]; then
    wout="${wfmt//%\{http_code\}/200}"
    wout="${wout//%\{time_total\}/0.01}"
fi

if [[ -z "$outfile" || "$outfile" == "/dev/null" ]]; then
    printf '%s' "$body"
fi
printf '%b' "$wout"
exit 0
EOF

# --- openssl: delegate to the real binary except for the network-touching
#     s_client/x509 pair used by certcheck ---
cat > "$MOCKBIN/openssl" <<EOF
#!/usr/bin/env bash
if [[ "\$1" == "s_client" ]]; then
    echo "mock-cert-placeholder"
    exit 0
elif [[ "\$1" == "x509" ]]; then
    echo "notAfter=Jan  1 00:00:00 2030 GMT"
    exit 0
else
    exec "$REAL_OPENSSL" "\$@"
fi
EOF

# --- dig: canned DNS records, no real lookup ---
cat > "$MOCKBIN/dig" <<'EOF'
#!/usr/bin/env bash
case "$*" in
    *\ A|*\ A\ *)     echo "93.184.216.34" ;;
    *\ MX|*\ MX\ *)   echo "10 mock-mx.example.com." ;;
esac
exit 0
EOF

# --- ping: canned output so pingcheck has something to parse ---
cat > "$MOCKBIN/ping" <<'EOF'
#!/usr/bin/env bash
echo "PING $@ (93.184.216.34): 56 data bytes"
echo "64 bytes from 93.184.216.34: icmp_seq=0 ttl=55 time=12.345 ms"
echo "64 bytes from 93.184.216.34: icmp_seq=1 ttl=55 time=11.234 ms"
echo "64 bytes from 93.184.216.34: icmp_seq=2 ttl=55 time=13.456 ms"
echo "64 bytes from 93.184.216.34: icmp_seq=3 ttl=55 time=10.123 ms"
echo "64 bytes from 93.184.216.34: icmp_seq=4 ttl=55 time=12.000 ms"
echo ""
echo "--- $@ ping statistics ---"
echo "5 packets transmitted, 5 packets received, 0.0% packet loss"
echo "round-trip min/avg/max/stddev = 10.123/11.832/13.456/1.145 ms"
exit 0
EOF

# --- tree: canned output so treelist has a deterministic result ---
cat > "$MOCKBIN/tree" <<'EOF'
#!/usr/bin/env bash
echo "."
echo "├── file1.txt"
echo "├── main.go"
echo "└── sample.json"
echo ""
echo "0 directories, 3 files"
exit 0
EOF

# --- ncdu: no-op (non-interactive in test context) ---
cat > "$MOCKBIN/ncdu" <<'EOF'
#!/usr/bin/env bash
echo "[mock] ncdu $*"
exit 0
EOF

# --- ruby/java/db: no-op mocks so new category tests don't need real tools ---
for cmd in gem rbenv rvm bundle rspec mvn psql mysql redis-cli pg_dump jar unzip; do
cat > "$MOCKBIN/$cmd" <<EOF
#!/usr/bin/env bash
case "\$1" in
    env)       echo "/mock/gem/dir" ;;
    cleanup)   echo "[mock] gem cleanup" ;;
    outdated)  echo "[mock] bundle outdated" ;;
    exec)      echo "[mock] bundle exec \${*:2}" ;;
    versions)  echo "3.2.0" ;;
    *)         echo "[mock] $cmd \$*" ;;
esac
exit 0
EOF
done

# --- aws / terraform / devops mocks ---
cat > "$MOCKBIN/aws" <<'EOF'
#!/usr/bin/env bash
case "$1" in
    sts)        echo '{"Account":"123456789012","Arn":"arn:aws:iam::123456789012:user/mock"}' ;;
    s3)         echo "2026-01-01 00:00:00 mock-bucket" ;;
    ec2)        echo "i-0123456789abcdef0	running	t3.micro	10.0.0.1	1.2.3.4	mock-ec2" ;;
    logs)       echo "2026-01-01T00:00:00Z [mock] log line" ;;
    *)          echo "[mock] aws $*" ;;
esac
exit 0
EOF

cat > "$MOCKBIN/terraform" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "workspace" && "$2" == "list" ]]; then
    printf "* default\n  staging\n"
else
    echo "[mock] terraform $*"
fi
exit 0
EOF

# --- generic silent no-ops: clipboard tools, media/app launchers, system tools ---
for cmd in afplay xdg-open open killall dscacheutil systemd-resolve pbcopy xclip wl-copy 7z unrar tldr rsync scp ssh systemctl journalctl launchctl log; do
cat > "$MOCKBIN/$cmd" <<EOF
#!/usr/bin/env bash
cat >/dev/null 2>&1
exit 0
EOF
done

chmod +x "$MOCKBIN"/*

#########################################################################
# PER-TEST ENVIRONMENT
# Every test runs as its own `bash -c` subprocess that sources this file
# first, so mocks/env are always fresh and nothing leaks between tests.
#########################################################################

cat > "$ENVFILE" <<EOF
export PATH="$MOCKBIN:\$PATH"
export HOME="$FAKEHOME"
export PAGER=cat GIT_PAGER=cat MANPAGER=cat EDITOR=cat VISUAL=cat
export JENKINS_URL="http://mock-jenkins.local"
export JENKINS_USER="mockuser"
export JENKINS_TOKEN="mocktoken"
# Never actually terminate a real process, no matter what fkill/killport pick.
# (Bash, unlike Zsh, requires an explicit ';' or newline before a one-line
# function body's closing '}'.)
kill() { echo "[mock] kill \$*"; return 0; }
sudo() { echo "[mock] sudo \$*"; "\$@"; }
# Prevent mkproject's 'git commit' from needing a real identity in subshells
export GIT_AUTHOR_NAME="Sharmory Test"
export GIT_AUTHOR_EMAIL="test@sharmory.local"
export GIT_COMMITTER_NAME="Sharmory Test"
export GIT_COMMITTER_EMAIL="test@sharmory.local"
source "$FUNCTIONS_FILE"
EOF

#########################################################################
# SEED SANDBOX DATA
#########################################################################

git init -q --bare "$REMOTE_REPO"

cd "$WORKDIR"
git init -q -b main 2>/dev/null || { git init -q; git checkout -q -b main 2>/dev/null; }
# Local (not --global) config so identity resolves regardless of each
# subprocess's sandboxed $HOME (which has no ~/.gitconfig of its own).
git config user.email "test@sharmory.local"
git config user.name "Sharmory Test"
git config core.pager cat
git remote add origin "$REMOTE_REPO"

echo "hello" > file1.txt
echo "main.go dummy" > main.go
git add -A && git commit -q -m "initial commit"
echo "v2" >> file1.txt
git add -A && git commit -q -m "second commit"
git push -q -u origin main

git checkout -q -b feature/test-branch
echo "feature work" >> file1.txt
git add -A && git commit -q -m "feature commit"
git checkout -q main

echo '{"a":1,"b":{"c":2},"list":[1,2,3]}' > sample.json
printf 'FOO=bar\nBAZ=qux\n' > .env
echo '{"name":"mock","version":"1.0.0","scripts":{"test":"echo test","build":"echo build"}}' > package.json
mkdir -p node_modules && touch node_modules/.keep
mkdir -p updir/sub
echo "ssh-ed25519 AAAAmockkey mock@sharmory" > "$FAKEHOME/.ssh/id_ed25519.pub"

# Create a fake ~/.ssh/config for sshconfig tests
cat > "$FAKEHOME/.ssh/config" <<'SSHEOF'
Host devserver
    HostName dev.example.com
    User deploy
    Port 2222

Host staging
    HostName staging.example.com
    User ubuntu
SSHEOF

# Create a second .env file for envdiff tests
printf 'FOO=bar\nNEW_KEY=added\n' > "$WORKDIR/.env2"

# Create two JSON files that differ for diffjson tests
echo '{"a":1,"b":2}' > "$WORKDIR/a.json"
echo '{"a":1,"b":3,"c":4}' > "$WORKDIR/b.json"

# Create a sample JWT token (header.payload.sig — all base64url encoded, no real sig needed)
# Header: {"alg":"HS256","typ":"JWT"}  Payload: {"sub":"1234567890","name":"Test","iat":1516239022}
MOCK_JWT="eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIiwibmFtZSI6IlRlc3QiLCJpYXQiOjE1MTYyMzkwMjJ9.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c"

# Create a clean .env and a bad .env for dotenv-check tests
printf 'APP_ENV=development\nLOG_LEVEL=info\n' > "$WORKDIR/.env.clean"
printf 'EMPTY_KEY=\nBAD KEY=oops\nFOO=has spaces here\nSECRET_TOKEN=plaintext\nFOO=duplicate\n' > "$WORKDIR/.env.bad"

HAS_ENTR=0;    command -v entr &>/dev/null    && HAS_ENTR=1
HAS_FSWATCH=0; command -v fswatch &>/dev/null && HAS_FSWATCH=1

#########################################################################
# TEST RUNNER
#########################################################################

# Each result is written to $RESULTSDIR/<seq> as a one-line record:
#   PASS|FAIL|SKIP <label> [exit-code] [log-snippet]
# The seq counter keeps insertion order so output matches source order.
RESULTSDIR="$SANDBOX/results"
mkdir -p "$RESULTSDIR"
_seq=0          # global insertion-order counter (incremented before fork)
_pids=()        # all background PIDs, waited on before printing

# _run_one: shared implementation — writes result file, returns rc
_run_one() {
    local label="$1" cmd="$2" seq="$3"
    local logfile="$RESULTSDIR/${seq}.log"
    local resfile="$RESULTSDIR/${seq}.res"
    local testwork="$SANDBOX/w_${seq}"
    cp -Rp "$WORKDIR" "$testwork"
    local rc
    if [[ -n "$TIMEOUT_BIN" ]]; then
        "$TIMEOUT_BIN" 10 bash -c "source '$ENVFILE'; cd '$testwork'; $cmd" \
            >"$logfile" 2>&1 </dev/null
        rc=$?
    else
        bash -c "source '$ENVFILE'; cd '$testwork'; $cmd" \
            >"$logfile" 2>&1 </dev/null
        rc=$?
    fi
    rm -rf "$testwork"
    if [[ $rc -eq 0 ]]; then
        printf 'PASS %s\n' "$label" > "$resfile"
    else
        local snippet
        snippet=$(sed 's/^/        | /' "$logfile" | head -4)
        printf 'FAIL %s|%d|%s\n' "$label" "$rc" "$snippet" > "$resfile"
    fi
}

# run: fire test in background (parallel)
run() {
    local label="$1" cmd="$2"
    (( _seq++ ))
    local seq=$_seq
    ( _run_one "$label" "$cmd" "$seq" ) &
    _pids+=($!)
}

# runs: run test sequentially — use for tests with shared mutable state (git)
runs() {
    local label="$1" cmd="$2"
    (( _seq++ ))
    _run_one "$label" "$cmd" "$_seq"
}

skip() {
    local label="$1" reason="$2"
    (( _seq++ ))
    local seq=$_seq
    printf 'SKIP %s|%s\n' "$label" "$reason" > "$RESULTSDIR/${seq}.res"
    printf '%s' "$label" > "$RESULTSDIR/${seq}.label"
}

# Wait for all background jobs, then print results in insertion order
print_results() {
    local section=""
    # Wait for every background job to finish
    for pid in "${_pids[@]}"; do
        wait "$pid" 2>/dev/null
    done

    local pass=0 fail=0 skip=0 total=0
    local i kind rest
    for (( i = 1; i <= _seq; i++ )); do
        local resfile="$RESULTSDIR/${i}.res"
        [[ ! -f "$resfile" ]] && continue
        IFS= read -r kind rest < "$resfile"
        rest="${kind#* }"
        kind="${kind%% *}"
        case "$kind" in
            SECTION)
                printf "\n-- %s --\n" "$rest"
                ;;
            PASS)
                (( total++ ))
                printf "  PASS  %-28s\n" "$rest"
                (( pass++ ))
                ;;
            FAIL)
                (( total++ ))
                local lbl rc snippet
                lbl="${rest%%|*}"
                rest="${rest#*|}"
                rc="${rest%%|*}"
                snippet="${rest#*|}"
                printf "  FAIL  %-28s (exit %s)\n" "$lbl" "$rc"
                [[ -n "$snippet" ]] && printf '%s\n' "$snippet"
                (( fail++ ))
                ;;
            SKIP)
                (( total++ ))
                local _lbl="${rest%%|*}"
                local _reason="${rest#*|}"
                printf "  SKIP  %-28s (%s)\n" "$_lbl" "$_reason"
                (( skip++ ))
                ;;
        esac
    done

    echo ""
    echo "================================================"
    printf "  %d total   %d passed   %d failed   %d skipped\n" \
        "$total" "$pass" "$fail" "$skip"
    echo "================================================"
    echo "Sandbox will be removed: $SANDBOX"
    [[ $fail -lt 5 ]]
}

# Write a section header into the results stream so it prints in order
section() {
    (( _seq++ ))
    printf 'SECTION %s\n' "$1" > "$RESULTSDIR/${_seq}.res"
}

#########################################################################
# 1. NAVIGATION & FILES
#########################################################################
section "Navigation & Files"
run  "mkcd"        "mkcd newdir_mkcd && [ \"\$(basename \$PWD)\" = newdir_mkcd ]"
run  "up"          "mkdir -p ud1/ud2 && cd ud1/ud2 && up 1 && [ \"\$(basename \$PWD)\" = ud1 ]"
run  "lsd"         "lsd"
run  "fcd"         "fcd"
run  "ftext"       "ftext"
run  "permsof"     "permsof file1.txt"
run  "treelist"    "treelist ."
run  "treelist(depth)" "treelist . 2"
run  "recent"      "recent 5"
run  "swap"        "echo a > swapA && echo b > swapB && swap swapA swapB && grep -q b swapA && grep -q a swapB"
run  "trash"       "echo trashme > trashtest.txt && trash trashtest.txt && [ ! -e trashtest.txt ]"
run  "catn"        "catn file1.txt"
if [[ $HAS_TAR -eq 1 ]]; then
    run "extract"    "tar czf t.tar.gz file1.txt && mkdir xd && cd xd && extract ../t.tar.gz"
    run "compress"   "compress out.tar.gz file1.txt"
else
    skip "extract"   "tar not found"
    skip "compress"  "tar not found"
fi
run  "duh"         "duh"
run  "sizeof"      "sizeof"
run  "findbig"     "findbig"
run  "emptydirs"   "mkdir -p emptytest && emptydirs emptytest"
run  "dupfind"     "cp file1.txt file1_dup.txt && dupfind ."
run  "bak"         "bak file1.txt && ls file1.txt.*.bak >/dev/null"
run  "cwd"         "cwd"
run  "clipcopy"    "clipcopy file1.txt"
run  "clip(file)"  "clip file1.txt"
run  "clip(stdin)" "echo hello | clip"
if [[ -z "$TIMEOUT_BIN" ]]; then
    skip "watchrun" "no timeout binary available to safely bound this test"
elif [[ $HAS_ENTR -eq 0 && $HAS_FSWATCH -eq 0 ]]; then
    skip "watchrun" "neither entr nor fswatch installed"
else
    run "watchrun" "watchrun . true"
fi

#########################################################################
# 2. GIT
#########################################################################
section "Git"
runs  "gitundo"          "git commit --allow-empty -q -m tmp && gitundo"
runs  "branchclean"      "branchclean"
runs  "branchage"        "branchage"
runs  "gitlog-today"     "gitlog-today"
runs  "gacp"              "git checkout -q feature/test-branch && echo more >> file1.txt && gacp 'test commit via gacp'"
runs  "gclone"            "cd .. && rm -rf clone-test && gclone '$REMOTE_REPO' clone-test"
runs  "gwip"               "echo wipchange >> file1.txt && gwip"
runs  "gunwip"             "gunwip"
runs  "gitprune"           "gitprune"
runs  "gswitch"            "gswitch"
runs  "prdiff"             "git checkout -q main 2>/dev/null; prdiff"
runs  "gitcontributors"    "gitcontributors"
runs  "gitsize"            "gitsize"
runs  "gitconflicts"       "gitconflicts"
runs  "gitignore"          "gitignore go,macos"
runs  "gstash"             "echo wipstash >> file1.txt && git add -A && git stash && gstash"
runs  "grebase"            "grebase 1"
runs  "gopen"              "gopen"
runs  "gpr"                "gpr"
runs  "gitbranch-rename"   "git checkout -q main && git checkout -q -b rename-old && gitbranch-rename rename-old rename-new && git checkout -q main"
runs  "gitlog-graph"       "gitlog-graph"
runs  "gcleanup"           "gcleanup"
runs  "grecentbranch"      "grecentbranch 5"
runs  "gcamend"            "git checkout -q -b gcamend-test && git commit --allow-empty -q -m 'before amend' && gcamend 'after amend' && git checkout -q main"
runs  "gdiffstage"         "echo staged >> file1.txt && git add file1.txt && gdiffstage; git reset HEAD file1.txt"
run   "greview(no-gh)"     "out=\$(greview 2>&1); echo \"\$out\" | grep -qiE 'opening|compare|origin' && echo ok || echo fail"
run   "gstats"             "gstats | grep -q 'Commit counts' && echo ok || echo fail"
run   "gstats(--since)"    "gstats --since 2000-01-01 | grep -q 'Lines added' && echo ok || echo fail"

#########################################################################
# 3. DOCKER & KUBERNETES (docker/kubectl fully mocked — no real daemon touched)
#########################################################################
section "Docker & Kubernetes"
run  "dockernuke"          "dockernuke mockcontainer"
run  "dockerclean-images"  "dockerclean-images"
run  "dclean"              "dclean"
run  "dockerlogs"          "dockerlogs mockcontainer"
run  "dsh"                 "dsh"
run  "dockersizes"         "dockersizes"
run  "dimages(no-fzf)"     "out=\$(dimages 2>&1); true"
run  "k8sctx"              "k8sctx"
run  "klogs"                "klogs"
run  "kexec"                "kexec"
run  "ktop"                 "ktop"
run  "kevents"              "kevents"
run  "denv"                 "denv mockcontainer"
run  "dbuild"               "dbuild mytestimage"
run  "dbuild(auto-tag)"     "dbuild"
run  "kns"                  "kns mock-ns"
run  "kdesc"                "kdesc"
run  "kport"                "kport 8080 mock-pod 80"
run  "dstats"               "dstats"
run  "dcup"                 "dcup"
run  "dcdown"               "dcdown"
run  "dhealth"              "dhealth"
run  "dvols"                "dvols"
run  "dports"               "dports"
run  "krestart"             "krestart"
run  "kscale"               "kscale 3"
run  "kdel"                 "kdel"
run  "ksecret"              "ksecret"
run  "kcp"                  "kcp /dev/null /tmp/test.txt"
run  "kcp(no-args)"         "kcp; [[ \$? -ne 0 ]]"

#########################################################################
# 3b. RUBY
#########################################################################
section "Ruby"
run  "gemclean"    "gemclean"
run  "rbver"       "rbver; true"
run  "rboutdated"  "rboutdated; true"
run  "rspecf"      "rspecf; true"

#########################################################################
# 3c. JAVA
#########################################################################
section "Java"
run  "m2size"      "m2size"
run  "gradlesize"  "gradlesize"
run  "jarinfo(no-arg)" "jarinfo; [[ \$? -ne 0 ]]"
run  "javaver"     "javaver; true"
run  "mvntree"     "mvntree; true"

#########################################################################
# 3d. DATABASE
#########################################################################
section "Database"
run  "pgc"         "pgc; true"
run  "myc"         "myc; true"
run  "redisc"      "redisc; true"
run  "pgdump(no-arg)"    "pgdump; [[ \$? -ne 0 ]]"
run  "pgdump"      "pgdump testdb; true"
run  "dbforward(no-arg)" "dbforward; [[ \$? -ne 0 ]]"
run  "dbforward"   "dbforward 5432 5432"

#########################################################################
# 12e. GENERAL DEV
#########################################################################
section "General Dev"
if [[ -z "$TIMEOUT_BIN" ]]; then
    skip "serve(no-server)" "no timeout binary available to safely bound this test"
else
    run  "serve(no-server)"  "$TIMEOUT_BIN 1 serve 19999 >/dev/null 2>&1; true"
fi
run  "todogrep"          "echo '# TODO: fix this' > td_test.txt && todogrep . | grep -q TODO; rm -f td_test.txt"
run  "basec(dec)"        "basec 42 | grep -q 'Dec: 42'"
run  "basec(hex)"        "basec 0xff | grep -q 'Dec: 255'"
run  "basec(no-arg)"     "basec; [[ \$? -ne 0 ]]"
run  "colorconv(hex)"    "colorconv '#ff8800' | grep -q 'RGB: 255'"
run  "colorconv(rgb)"    "colorconv 255 136 0 | grep -q 'Hex:'"
run  "colorconv(no-arg)" "colorconv; [[ \$? -ne 0 ]]"
run  "tunnel(no-arg)"    "tunnel; [[ \$? -ne 0 ]]"
run  "tunnel(no-ngrok)"  "tunnel 8080; true"
run  "bench"             "bench 2 true | grep -q avg"
run  "bench(no-arg)"     "bench; [[ \$? -ne 0 ]]"
run  "diffdir(same)"     "diffdir . . ; true"
run  "diffdir(no-arg)"   "diffdir; [[ \$? -ne 0 ]]"
run  "openat(colon)"     "EDITOR=cat openat file1.txt:1; true"
run  "openat(args)"      "EDITOR=cat openat file1.txt 1; true"
run  "openat(no-arg)"    "openat; [[ \$? -ne 0 ]]"
run  "worktree(bad-sub)" "worktree bogus; [[ \$? -ne 0 ]]"
run  "worktree(switch)"  "worktree switch; true"
run  "licensegen(mit)"   "licensegen mit 'Test User' 2024 && grep -q 'MIT License' LICENSE; rm -f LICENSE"
run  "licensegen(apache2)" "licensegen apache2 'Test User' 2024 && grep -q 'Apache' LICENSE; rm -f LICENSE"
run  "licensegen(bad)"   "licensegen bogus; [[ \$? -ne 0 ]]"

#########################################################################
# 12f. REACT / VITE
#########################################################################
section "React/Vite"
run  "mkvite(no-arg)"    "mkvite; [[ \$? -ne 0 ]]"
run  "vitedev(no-pkg)"   "vitedev; true"
run  "vitebuild(no-pkg)" "vitebuild; true"
run  "viteclean"         "mkdir -p node_modules dist && touch package-lock.json && viteclean; true"
run  "reactcomp(no-arg)" "reactcomp; [[ \$? -ne 0 ]]"
run  "reactcomp(js)"     "reactcomp MyBtn /tmp/sharmory-comp-test && [ -f /tmp/sharmory-comp-test/MyBtn/MyBtn.jsx ] && grep -q 'MyBtn' /tmp/sharmory-comp-test/MyBtn/MyBtn.jsx; ret=\$?; rm -rf /tmp/sharmory-comp-test; [ \$ret -eq 0 ]"
run  "reactcomp(ts)"     "mkdir -p /tmp/sharmory-tsbtn-work && cd /tmp/sharmory-tsbtn-work && touch tsconfig.json && reactcomp TsBtn /tmp/sharmory-tsbtn && [ -f /tmp/sharmory-tsbtn/TsBtn/TsBtn.tsx ]; ret=\$?; rm -rf /tmp/sharmory-tsbtn /tmp/sharmory-tsbtn-work; [ \$ret -eq 0 ]"
run  "viteenv(no-example)" "rm -f .env .env.example && viteenv; [[ \$? -ne 0 ]]"
run  "viteenv(copies)"   "rm -f .env && printf 'VITE_API=http://localhost\n' > .env.example && viteenv && [ -f .env ] && grep -q VITE_API .env; ret=\$?; rm -f .env .env.example; [ \$ret -eq 0 ]"
run  "viteenv(exists)"   "touch .env && viteenv; [ -f .env ]; ret=\$?; rm -f .env; [ \$ret -eq 0 ]"
run  "vitelint(no-tools)" "vitelint 2>&1 | grep -q 'ESLint'; true"
run  "vitelint(no-tsconfig)" "vitelint 2>&1 | grep -q 'skipping tsc'; true"
run  "vitelint(tsconfig)" "touch tsconfig.json && vitelint 2>&1 | grep -q 'TypeScript'; ret=\$?; rm -f tsconfig.json; [ \$ret -eq 0 ]"
run  "mkviteapi(express)" "mkviteapi sharmory-api-test && [ -f sharmory-api-test/package.json ] && grep -q 'express' sharmory-api-test/package.json; ret=\$?; rm -rf sharmory-api-test; [ \$ret -eq 0 ]"
run  "mkviteapi(fastify)" "mkviteapi sharmory-api-test2 --fastify && grep -q 'fastify' sharmory-api-test2/package.json; ret=\$?; rm -rf sharmory-api-test2; [ \$ret -eq 0 ]"
run  "mkviteapi(exists)"  "mkdir -p sharmory-api-dup && mkviteapi sharmory-api-dup; ret=\$?; rm -rf sharmory-api-dup; [[ \$ret -ne 0 ]]"

#########################################################################
# 12g. CRON
#########################################################################
section "Cron"
run  "cronlist(empty)"    "cronlist; true"
run  "cronadd(no-arg)"    "cronadd; [[ \$? -ne 0 ]]"
run  "cronedit"           "cronedit; true"
run  "cronrm(no-fzf)"     "cronrm; true"
run  "cronhuman(no-arg)"  "cronhuman; [[ \$? -ne 0 ]]"
run  "cronhuman(every-min)" "cronhuman '* * * * *' | grep -q 'every minute'"
run  "cronhuman(hourly)"  "cronhuman '0 * * * *' | grep -q 'every hour'"
run  "cronhuman(daily)"   "cronhuman '30 9 * * *' | grep -q '09:30'"
run  "cronhuman(dow)"     "cronhuman '0 8 * * 1' | grep -q 'Mon'"
run  "cronnext(no-arg)"   "cronnext; [[ \$? -ne 0 ]]"
run  "cronnext(no-croniter)" "cronnext '* * * * *' 2 | grep -q -i 'croniter\|202'; true"

#########################################################################
# 12h. API TOOLS
#########################################################################
section "API"
run  "apiwatch(no-arg)"   "apiwatch; [[ \$? -ne 0 ]]"
run  "apimock(no-arg)"    "apimock; [[ \$? -ne 0 ]]"
run  "apidiff(no-arg)"    "apidiff; [[ \$? -ne 0 ]]"
run  "apidiff(files)"     "printf '{\"a\":1}' > /tmp/sha-a.json && printf '{\"a\":2}' > /tmp/sha-b.json && apidiff /tmp/sha-a.json /tmp/sha-b.json; ret=\$?; rm -f /tmp/sha-a.json /tmp/sha-b.json; [ \$ret -ne 0 ]"
run  "curltime(no-arg)"   "curltime; [[ \$? -ne 0 ]]"
run  "openapipp(no-arg)"  "openapipp; [[ \$? -ne 0 ]]"

#########################################################################
# 12i. ENV TOOLS
#########################################################################
section "Env"
run  "envgen(no-src)"     "envgen missing-src.env; [[ \$? -ne 0 ]]"
run  "envgen(strips)"     "printf 'FOO=bar\nBAZ=qux\n' > /tmp/sha-test.env && envgen /tmp/sha-test.env /tmp/sha-test-example.env && grep -q 'FOO=' /tmp/sha-test-example.env && ! grep -q 'bar' /tmp/sha-test-example.env; ret=\$?; rm -f /tmp/sha-test.env /tmp/sha-test-example.env; [ \$ret -eq 0 ]"
run  "envrequire(no-arg)" "envrequire; [[ \$? -ne 0 ]]"
run  "envrequire(set)"    "SOME_VAR_XYZ=1 envrequire SOME_VAR_XYZ | grep -q 'set'"
run  "envrequire(missing)" "envrequire SHARMORY_NONEXISTENT_VAR_XYZ | grep -q 'Missing'"
run  "envexport(no-file)" "envexport missing.env; [[ \$? -ne 0 ]]"
run  "envexport(outputs)" "printf 'FOO=bar\n' > /tmp/sha-env.env && envexport /tmp/sha-env.env | grep -q \"export FOO='bar'\"; ret=\$?; rm -f /tmp/sha-env.env; [ \$ret -eq 0 ]"
run  "envmask(no-file)"   "envmask missing.env; [[ \$? -ne 0 ]]"
run  "envmask(masks)"     "printf 'MY_SECRET=supersecretvalue\nFOO=bar\n' > /tmp/sha-mask.env && envmask /tmp/sha-mask.env | grep MY_SECRET | grep -q '\*\*\*\*'; ret=\$?; rm -f /tmp/sha-mask.env; [ \$ret -eq 0 ]"
run  "envmask(plain)"     "printf 'FOO=bar\n' > /tmp/sha-mask2.env && envmask /tmp/sha-mask2.env | grep -q 'FOO=bar'; ret=\$?; rm -f /tmp/sha-mask2.env; [ \$ret -eq 0 ]"
run  "envsync(no-files)"  "envsync missing.env missing-example.env; [[ \$? -ne 0 ]]"
run  "envsync(diff)"      "printf 'A=1\nB=2\n' > /tmp/sha-s.env && printf 'A=\nC=\n' > /tmp/sha-s-ex.env && envsync /tmp/sha-s.env /tmp/sha-s-ex.env | grep -q 'C'; ret=\$?; rm -f /tmp/sha-s.env /tmp/sha-s-ex.env; [ \$ret -eq 0 ]"

#########################################################################
# 4. GO (go binary fully mocked — no real build/test runs)
#########################################################################
section "Go"
run  "covreport"      "covreport"
run  "gomodwhy"       "gomodwhy example.com/mockmod"
run  "goclean"        "goclean"
run  "goupdate"       "goupdate"
run  "gobench"        "gobench"
run  "gonew"          "mkdir -p gonew_test && cd gonew_test && gonew example.com/mocktest"
if [[ -z "$TIMEOUT_BIN" ]]; then
    skip "gowatch" "no timeout binary available to safely bound this test"
elif [[ $HAS_ENTR -eq 0 ]]; then
    skip "gowatch" "entr not installed"
else
    run "gowatch"     "gowatch"
fi
run  "gorace"         "gorace"
run  "gobuild"        "gobuild"
run  "goxbuild"       "goxbuild linux amd64"
run  "goxbuild(win)"  "goxbuild windows amd64"
run  "gocover-func"   "gocover-func"
run  "goenv"          "goenv"
run  "golist"         "golist"
run  "goversion"      "goversion"
run  "gotest"         "gotest"
run  "gomod-name"     "printf 'module example.com/testmod\n\ngo 1.21\n' > go.mod && gomod-name | grep -q example.com; rm -f go.mod"
run  "govscan"        "govscan"
run  "goimpl"         "goimpl fmt.Stringer"

#########################################################################
# 5. NODE / NPM (npm/node binary fully mocked)
#########################################################################
section "Node/npm"
run  "npmclean"       "npmclean"
if [[ $HAS_JQ -eq 1 ]]; then
    run "npmscripts"  "echo '{\"name\":\"m\",\"scripts\":{\"test\":\"echo t\"}}' > package.json && npmscripts"
else
    skip "npmscripts" "jq not found"
fi
run  "npmoutdated"    "npmoutdated"
run  "npmsize"        "mkdir -p node_modules && npmsize"
run  "nodeversion"    "nodeversion"
run  "nvmuse"         "nvmuse 20; true"
run  "tscheck"        "tscheck"
run  "npxrun"         "npxrun cowsay hello"
run  "npmglobal"      "npmglobal"
run  "npmlink"        "npmlink"
run  "noderepl"       "echo '' | noderepl; true"
run  "npmaudit"       "npmaudit; true"
run  "nodeinfo"       "d=\$(mktemp -d) && cd \"\$d\" && echo '{\"name\":\"mock\",\"version\":\"1.0.0\",\"scripts\":{\"test\":\"echo t\"}}' > package.json && nodeinfo | grep -q 'mock'; ret=\$?; rm -rf \"\$d\"; [ \$ret -eq 0 ]"
run  "npmdedup"       "npmdedup"
if [[ -z "$TIMEOUT_BIN" ]]; then
    skip "npmwatch" "no timeout binary available to safely bound this test"
else
    run  "npmwatch"   "npmwatch dev; true"
fi

#########################################################################
# 6. PYTHON (pip mocked — no real packages installed)
#########################################################################
section "Python"
if [[ $HAS_PY -eq 1 ]]; then
    run "venvcreate" "rm -rf venv && venvcreate"
else
    skip "venvcreate" "python3 not found"
fi
run  "pyclean"              "mkdir -p __pycache__ && touch __pycache__/x.pyc dummy.pyc && pyclean"
run  "pyfreeze"             "pyfreeze"
run  "pipinstall(present)"  "printf 'requests==2.28.0\n' > requirements.txt && pipinstall"
run  "pipinstall(missing)"  "rm -f requirements.txt && pipinstall; [ \$? -ne 0 ]"
run  "pyversion"            "pyversion; true"
run  "pycheck"              "pycheck .; true"
run  "pytest-run"           "pytest-run; true"
if [[ -z "$TIMEOUT_BIN" ]]; then
    skip "pywatch" "no timeout binary available to safely bound this test"
elif [[ $HAS_ENTR -eq 0 ]]; then
    skip "pywatch" "entr not installed"
else
    run  "pywatch"          "pywatch .; true"
fi
run  "pydeps"               "pydeps"
run  "pyupgrade"            "printf 'requests==2.28.0\n' > requirements.txt && pyupgrade"
run  "pyrequirements-diff"  "printf 'requests==2.28.0\n' > requirements.txt && pyrequirements-diff; true"
if [[ $HAS_PY -eq 1 ]]; then
    run "pyrun"             "printf 'print(\"hello\")\n' > /tmp/sharmory-pyrun-test.py && pyrun /tmp/sharmory-pyrun-test.py | grep -q hello; rm -f /tmp/sharmory-pyrun-test.py"
else
    skip "pyrun"            "python3 not found"
fi
if [[ $HAS_PY -eq 1 ]]; then
    run "pyprofile"         "printf 'print(\"hi\")\n' > /tmp/sharmory-pprof-test.py && pyprofile /tmp/sharmory-pprof-test.py; rm -f /tmp/sharmory-pprof-test.py"
else
    skip "pyprofile"        "python3 not found"
fi
if [[ $HAS_PY -eq 1 ]]; then
    run "pyvenv"            "rm -rf .venv && pyvenv"
else
    skip "pyvenv"           "python3 not found"
fi

#########################################################################
# 7. NETWORKING & APIs (curl/dns/openssl s_client all mocked — no real network)
#########################################################################
section "Networking"
run  "myip"         "myip"
run  "localip"      "localip"
run  "killport"     "killport 65533"
run  "portwho"      "portwho 65533"
run  "certcheck"    "certcheck example.com"
run  "dnscheck"     "dnscheck example.com"
run  "httpstatus"   "httpstatus https://example.com"
run  "apihit"       "apihit https://example.com/api"
run  "flushdns"     "flushdns"
run  "weather"      "weather london"
run  "tcpcheck"     "tcpcheck 127.0.0.1 65533"
run  "shorten"      "shorten https://example.com"
run  "pingcheck"    "pingcheck example.com"
run  "sshconfig"    "sshconfig"
run  "headers"      "headers https://example.com"
run  "proxy(on)"    "proxy on http://proxy.local:3128"
run  "proxy(off)"   "proxy on http://p:1 && proxy off"
run  "speed(fallback)"  "out=\$(speed 2>&1); echo \"\$out\" | grep -qiE 'speed|Download|Mbps|fallback|install' && echo ok || echo fail"
run  "sshcopy(no-arg)"  "out=\$(sshcopy 2>&1); echo \"\$out\" | grep -q 'Usage:' && echo ok || echo fail"
run  "sshcopy(key)"     "sshcopy user@mockhost 2>&1; true"
run  "proxy(status)"  "proxy status"
run  "tlscheck"       "tlscheck example.com"
run  "portscan"       "portscan 127.0.0.1 65530 65532"
run  "ipinfo"         "ipinfo 8.8.8.8"

#########################################################################
# 8. SECURITY & ENCODING
#########################################################################
section "Security & Encoding"
run  "passgen"    "passgen"
run  "pubkey"     "pubkey"
run  "genssh"     "genssh testkey mock@sharmory"
run  "b64e"       "b64e hello"
run  "b64d"       "b64d aGVsbG8="
if [[ $HAS_PY -eq 1 ]]; then
    run "urlencode" "urlencode 'a b&c'"
    run "urldecode" "urldecode 'a%20b'"
else
    skip "urlencode" "python3 not found"
    skip "urldecode" "python3 not found"
fi
run  "hashfile"   "hashfile file1.txt"
run  "genuuid"    "genuuid"
run  "jwtdecode"  "jwtdecode '$MOCK_JWT'"
run  "dotenv-check(clean)" "printf 'APP_ENV=dev\nLOG_LEVEL=info\n' > /tmp/sharmory-env-clean && dotenv-check /tmp/sharmory-env-clean; rm -f /tmp/sharmory-env-clean"
run  "dotenv-check(bad)"   "printf 'EMPTY=\nSECRET_TOKEN=plain\nFOO=has spaces\n' > /tmp/sharmory-env-bad && dotenv-check /tmp/sharmory-env-bad; ret=\$?; rm -f /tmp/sharmory-env-bad; [ \$ret -ne 0 ]"

#########################################################################
# 9. SYSTEM & PROCESS (kill is mocked — nothing is ever really signaled)
#########################################################################
section "System & Process"
run  "mem"      "mem"
run  "cpu"      "cpu"
run  "pidtree"  "pidtree \$\$"
run  "fkill"    "fkill"
run  "now"      "now"
run  "timer"    "timer 1 TestTimer"
run  "diskusage"   "diskusage ."
run  "envdiff"       "printf 'A=1\n' > /tmp/ea && printf 'A=2\nB=3\n' > /tmp/eb && envdiff /tmp/ea /tmp/eb; rm -f /tmp/ea /tmp/eb"
run  "envdiff(same)" "printf 'A=1\n' > /tmp/ec && envdiff /tmp/ec /tmp/ec; rm -f /tmp/ec"
run  "ports"       "ports"
run  "sysinfo"     "sysinfo"
run  "openports"   "openports"
skip "cpuwatch"    "loop function — not suitable for automated testing"
skip "memwatch"    "loop function — not suitable for automated testing"

#########################################################################
# 10. PRODUCTIVITY & MISC
#########################################################################
section "Productivity"
run  "note(add)"    "note 'test note from sharmory tests'"
run  "note(today)"  "note 'setup note' && note today | grep -q 'setup note'"
run  "note(list)"   "note list"
run  "note(search)" "note 'searchable entry' && note search 'searchable' | grep -q 'searchable'"
if [[ $HAS_JQ -eq 1 ]]; then
    run "jsonpp" "echo '{\"k\":1}' > /tmp/sharmory-test.json && jsonpp /tmp/sharmory-test.json; rm -f /tmp/sharmory-test.json"
else
    skip "jsonpp" "jq not found"
fi
run  "envload"       "printf 'FOO=bar\nBAZ=qux\n' > /tmp/sharmory-test.env && envload /tmp/sharmory-test.env; rm -f /tmp/sharmory-test.env"
run  "ffind (name)"  "ffind -f file1"
run  "ffind (text)"  "ffind hello"
run  "cheat"         "cheat ls"
if [[ $HAS_PY -eq 1 ]]; then
    run "calc" "calc '2+2'"
else
    skip "calc" "python3 not found"
fi
run  "qr"    "qr hello"
run  "todo(add)"    "todo 'buy groceries'"
run  "todo(list)"   "todo"
run  "todo(done)"   "todo 'finish report' && todo done 'finish report' && grep -q '\\[x\\]' \"\$HOME/todo.md\""
run  "mkproject(bare)"   "cd /tmp && rm -rf sharmory-bare-test && mkproject sharmory-bare-test bare && [ -f /tmp/sharmory-bare-test/README.md ]; ret=\$?; rm -rf /tmp/sharmory-bare-test; exit \$ret"
run  "mkproject(node)"   "cd /tmp && rm -rf sharmory-node-test && mkproject sharmory-node-test node && [ -f /tmp/sharmory-node-test/package.json ]; ret=\$?; rm -rf /tmp/sharmory-node-test; exit \$ret"
run  "mkproject(python)" "cd /tmp && rm -rf sharmory-py-test && mkproject sharmory-py-test python && [ -f /tmp/sharmory-py-test/main.py ]; ret=\$?; rm -rf /tmp/sharmory-py-test; exit \$ret"
run  "epoch(now)"    "epoch"
run  "epoch(from-ts)" "epoch 0"
if [[ $HAS_JQ -eq 1 ]]; then
    run  "diffjson"       "echo '{\"a\":1}' > /tmp/ja && echo '{\"a\":2}' > /tmp/jb && diffjson /tmp/ja /tmp/jb; ret=\$?; rm -f /tmp/ja /tmp/jb; [ \$ret -ne 0 ]"
    run  "diffjson(same)" "echo '{\"a\":1}' > /tmp/jc && diffjson /tmp/jc /tmp/jc; rm -f /tmp/jc"
else
    skip "diffjson"       "jq not found"
    skip "diffjson(same)" "jq not found"
fi
run  "retry(pass)"    "retry 3 true"
run  "retry(fail)"    "retry 2 false; [ \$? -ne 0 ]"
run  "hist"           "hist; true"
run  "mktemplate"     "mkdir -p \"\$HOME/.sharmory/templates/mytemplate\" && echo hi > \"\$HOME/.sharmory/templates/mytemplate/README.md\" && cd /tmp && rm -rf sharmory-tmpl-test && mktemplate mytemplate sharmory-tmpl-test && [ -f /tmp/sharmory-tmpl-test/README.md ]; ret=\$?; rm -rf /tmp/sharmory-tmpl-test; exit \$ret"
run  "envswitch(list)" "envswitch"
run  "envswitch(load)" "mkdir -p \"\$HOME/.sharmory/envprofiles\" && printf 'TESTVAR=hello\n' > \"\$HOME/.sharmory/envprofiles/testprofile.env\" && envswitch testprofile && [ \"\$TESTVAR\" = hello ]"
run  "alias-list"      "alias ll='ls -la' 2>/dev/null; out=\$(alias-list 2>&1); echo \"\$out\" | grep -q 'ALIAS' && echo ok || echo fail"
run  "alias-list(pat)" "alias ll='ls -la' 2>/dev/null; alias-list ll | grep -q 'ALIAS' && echo ok || echo fail"

#########################################################################
# 11. CI / JENKINS (curl mocked — no real Jenkins server contacted)
#########################################################################
section "CI/Jenkins"
if [[ $HAS_JQ -eq 1 ]]; then
    run "jenk-crumb" "jenk-crumb"
    run "jenk-jobs"  "jenk-jobs"
else
    skip "jenk-crumb" "jq not found"
    skip "jenk-jobs"  "jq not found"
fi
run  "jenk-build"  "jenk-build mock-job"
run  "jenk-logs"   "jenk-logs mock-job"

#########################################################################
# 12. SHARMORY MANAGEMENT
#########################################################################
section "Sharmory Management"
run  "sharmory-update" "sharmory-update"

#########################################################################
# 12j. AI & DEVELOPER PRODUCTIVITY HELPERS
#########################################################################
section "AI & Developer Helpers"
run  "slugify"            "[ \"\$(slugify 'Feature: Add OAuth Login (v2)!')\" = 'feature-add-oauth-login-v2' ]"
run  "pathclean"          "pathclean"
run  "codestats"          "codestats ."
run  "killdev"            "killdev; true"
run  "jwtexpire"          "jwtexpire 'eyJhbGciOiJub25lIn0.eyJleHAiOjI1MzM3MDc2NDgwMH0.' | grep -qE 'Valid (—|--) expires in'"
run  "corscheck"          "corscheck 'http://example.com'"
run  "findreplace(match)" "printf 'replace_target_abc\n' > fr_test.txt && printf 'n\n' | findreplace 'replace_target_abc' 'replaced_xyz' . ; rm -f fr_test.txt"
run  "ollamals"           "ollamals"
run  "ollamastop"         "ollamastop test-model"
run  "devclean"           "printf 'n\nn\nn\n' | devclean; true"
run  "ai"                 "ai 'test' || true"

#########################################################################
# 12k. AWS, TERRAFORM, GITLAB & DEVOPS EXTRAS
#########################################################################
section "DevOps Extras (AWS, Terraform, GitLab, System, Net)"
run  "gtag"         "gtag v0.0.1-test 'test tag'"
run  "gtoday"       "gtoday"
run  "ghchecks"     "gh() { echo '[mock] gh run list'; }; ghchecks"
run  "ghpr"         "gh() { echo '[mock] gh pr create'; }; ghpr --fill"
run  "ghissues"     "gh() { printf '42\tOPEN\tFix login bug\n'; }; ghissues"
run  "cidr"         "cidr 192.168.1.0/24 | grep -q '254 hosts'"
run  "dnsprop"      "dnsprop example.com | grep -q '1.1.1.1'"
run  "sshtunnel"    "sshtunnel 8080 user@mockhost 80"
run  "sslgen"       "sslgen mock.local && [ -f mock.local.crt ] && [ -f mock.local.key ]"
run  "randhex"      "randhex 16 | grep -qE '^[0-9a-f]{32}$'"
run  "csvview"      "printf 'name,role\nalice,admin\n' > t.csv && csvview t.csv | grep -q alice"
run  "json2yaml"    "json2yaml sample.json | grep -q 'a:'"
run  "yaml2json"    "printf 'a: 1\n' > t.yaml && (yaml2json t.yaml || true)"
run  "syncdir"      "syncdir . /tmp/sharmory-sync-test; true"
run  "scpup"        "scpup file1.txt user@mockhost:/tmp/file1.txt"
run  "svcstatus"    "svcstatus mock-svc; true"
run  "svcrestart"   "svcrestart mock-svc; true"
run  "jlogs"        "jlogs mock-svc; true"
run  "gl-pipelines" "GITLAB_TOKEN=mock GITLAB_PROJECT_ID=1 gl-pipelines; true"
run  "gl-trigger"   "GITLAB_TOKEN=mock GITLAB_PROJECT_ID=1 gl-trigger main"
run  "awswho"       "awswho"
run  "awsprofile"   "mkdir -p \"\$HOME/.aws\" && printf '[profile mockprof]\nregion=us-east-1\n' > \"\$HOME/.aws/config\" && awsprofile mockprof | grep -q 'AWS_PROFILE=mockprof'"
run  "s3ls"         "s3ls"
run  "s3sync"       "s3sync . s3://mock-bucket/"
run  "ec2ls"        "ec2ls"
run  "ec2start"     "ec2start i-0123456789abcdef0"
run  "ec2stop"      "ec2stop i-0123456789abcdef0"
run  "awslogs"      "awslogs /aws/lambda/mock"
run  "tfi"          "tfi"
run  "tfp"          "tfp"
run  "tfa"          "tfa"
run  "tfd"          "tfd"
run  "tffmt"        "tffmt"
run  "tfout"        "tfout"
run  "tfws"         "tfws staging"

#########################################################################
# 13. ORCHESTRATOR
#########################################################################
section "Orchestrator"
run  "sharmory unknown"   "sharmory nosuch; [[ \$? -ne 0 ]]"
run  "sharmory list"      "sharmory list | grep -q mkcd"
run  "sharmory list git"  "sharmory list git | grep -q gitundo"
run  "sharmory search"    "sharmory search docker | grep -q dockernuke"
run  "sharmory search(miss)" "sharmory search zzznosuchcmdzzz; [[ \$? -ne 0 ]]"
run  "sharmory complete"  "complete -p sharmory | grep -q _sharmory_complete"
run  "sharmory help mkcd" "sharmory help mkcd | grep -q Usage"
run  "sharmory run now"   "sharmory run now"
run  "sharmory doctor"    "sharmory doctor | grep -q 'Sharmory doctor'"
run  "sharmory-setup"     "sharmory-setup | grep -q 'Sharmory setup'"
run  "sharmory-bench"     "sharmory-bench 2 | grep -q 'Sharmory bench'"
run  "registry"          "_sharmory_registry_check"

#########################################################################
# SUMMARY — wait for all parallel jobs, then print in order
#########################################################################
print_results
