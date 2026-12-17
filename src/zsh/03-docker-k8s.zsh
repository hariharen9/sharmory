#########################################################################
# 3. DOCKER & KUBERNETES
#########################################################################

# Force stop and remove a container by name or ID
# Usage: dockernuke <container-name-or-id>
dockernuke() {
    if [ -z "$1" ]; then
        echo "Usage: dockernuke <container-name-or-id>"
        return 1
    fi
    docker stop "$1" 2>/dev/null
    docker rm -f "$1" 2>/dev/null
    echo "Removed: $1"
}

# List dangling Docker images and offer to remove them
dockerclean-images() {
    local dangling
    dangling=$(docker images -f "dangling=true" -q)
    if [ -z "$dangling" ]; then
        echo "No dangling images."
        return 0
    fi
    docker images -f "dangling=true"
    read "confirm?Remove these images? (y/N) "
    [[ "$confirm" == "y" ]] && docker rmi $dangling
}

# Remove all unused Docker data (containers, images, networks, build cache)
dclean() {
    docker system prune -af
}

# Tail logs (with timestamps) for a given container
# Usage: dockerlogs <container-name-or-id>
dockerlogs() {
    if [ -z "$1" ]; then
        echo "Usage: dockerlogs <container-name-or-id>"
        return 1
    fi
    docker logs -f --timestamps "$1"
}

# Interactively pick a running container via fzf and open a shell inside it
dsh() {
    _sharmory_need fzf || return 1
    local cid
    cid=$(docker ps --format '{{.ID}}\t{{.Names}}\t{{.Image}}' | fzf | awk '{print $1}')
    [ -z "$cid" ] && return 0
    docker exec -it "$cid" sh -c "command -v bash >/dev/null && exec bash || exec sh"
}

# Show human-readable sizes of local Docker images
dockersizes() {
    docker images --format '{{.Repository}}:{{.Tag}}\t{{.Size}}' | sort -k2 -h
}

# Interactively pick a local Docker image via fzf; run, inspect, or remove it
# Usage: dimages
dimages() {
    _sharmory_need fzf || return 1
    local selection action image
    selection=$(docker images --format '{{.Repository}}:{{.Tag}}\t{{.Size}}\t{{.ID}}' \
        | fzf --prompt="image> " \
              --header="Enter to act on image" \
              --preview='docker inspect {3} 2>/dev/null | head -40' \
              --preview-window=right:50%:wrap)
    [[ -z "$selection" ]] && return 0
    image=$(echo "$selection" | awk '{print $1}')
    echo "Image: $image"
    echo "Action: (r)un shell  (i)nspect  (d)elete  [r/i/d]:"
    read -r action
    case "$action" in
        r) docker run --rm -it "$image" sh ;;
        i) docker inspect "$image" | (command -v jq &>/dev/null && jq . || cat) ;;
        d)
            echo -n "Delete $image? (y/N) "
            read -r confirm
            [[ "$confirm" == "y" ]] && docker rmi "$image" || echo "Cancelled."
            ;;
        *) echo "Aborted." ;;
    esac
}

# Interactively pick a kubectl context and namespace via fzf, and switch to them
k8sctx() {
    _sharmory_need fzf || return 1
    _sharmory_need kubectl || return 1
    local ctx ns
    ctx=$(kubectl config get-contexts -o name | fzf --prompt="context> ")
    [ -z "$ctx" ] && return 1
    kubectl config use-context "$ctx"
    ns=$(kubectl get ns -o name | sed 's|namespace/||' | fzf --prompt="namespace> ")
    [ -z "$ns" ] && return 0
    kubectl config set-context --current --namespace="$ns"
    echo "Switched to context '$ctx', namespace '$ns'"
}

# Interactively pick a pod via fzf and stream its logs
klogs() {
    _sharmory_need fzf || return 1
    local pod
    pod=$(kubectl get pods -o name | fzf --prompt="pod> " | sed 's|pod/||')
    [ -z "$pod" ] && return 0
    kubectl logs -f "$pod" "$@"
}

# Interactively pick a pod via fzf and exec a shell into it
kexec() {
    _sharmory_need fzf || return 1
    local pod
    pod=$(kubectl get pods -o name | fzf --prompt="pod> " | sed 's|pod/||')
    [ -z "$pod" ] && return 0
    kubectl exec -it "$pod" -- sh -c "command -v bash >/dev/null && exec bash || exec sh"
}

# Show which pods are consuming the most CPU/memory (requires metrics-server)
ktop() {
    kubectl top pods --sort-by="${1:-cpu}"
}

# Describe events for the current namespace, most recent last
kevents() {
    kubectl get events --sort-by='.lastTimestamp'
}

# Print all environment variables of a running container
# Usage: denv <container-name-or-id>
denv() {
    if [[ -z "$1" ]]; then
        echo "Usage: denv <container-name-or-id>"
        return 1
    fi
    docker inspect --format='{{range .Config.Env}}{{println .}}{{end}}' "$1"
}

# Build a Docker image; auto-derives the tag from the current directory name
# Usage: dbuild [tag]
dbuild() {
    local tag=${1:-$(basename "$PWD")}
    echo "Building image: $tag"
    docker build -t "$tag" .
}

# Quickly switch the current kubectl namespace without changing context
# Usage: kns <namespace>
kns() {
    if [[ -z "$1" ]]; then
        echo "Usage: kns <namespace>"
        return 1
    fi
    kubectl config set-context --current --namespace="$1"
    echo "Namespace set to: $1"
}

# Interactively pick a pod via fzf and run kubectl describe on it
kdesc() {
    _sharmory_need fzf || return 1
    local pod
    pod=$(kubectl get pods -o name | fzf --prompt="describe pod> " | sed 's|pod/||')
    [[ -z "$pod" ]] && return 0
    kubectl describe pod "$pod"
}

# Forward a local port to a port on a pod
# Usage: kport <local-port> <pod-name> <remote-port>
kport() {
    if [[ -z "$1" || -z "$2" || -z "$3" ]]; then
        echo "Usage: kport <local-port> <pod-name> <remote-port>"
        return 1
    fi
    echo "Forwarding localhost:$1 → pod/$2:$3 (Ctrl-C to stop)"
    kubectl port-forward "pod/$2" "$1:$3"
}

# One-shot resource usage snapshot for all running containers
dstats() {
    docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.NetIO}}"
}

# Bring up docker-compose services in the background
dcup() {
    docker compose up -d "$@"
}

# Tear down docker-compose services
dcdown() {
    docker compose down "$@"
}

# Show health status of all containers that define a healthcheck
dhealth() {
    docker ps --format '{{.Names}}' | while read -r c; do
        local hstatus
        hstatus=$(docker inspect --format='{{if .State.Health}}{{.State.Health.Status}}{{else}}no-healthcheck{{end}}' "$c")
        printf "%-30s %s\n" "$c" "$hstatus"
    done
}

# Human-readable sizes of local Docker volumes
dvols() {
    docker system df -v --format '{{.Name}}\t{{.Size}}' 2>/dev/null || docker volume ls -q | while read -r v; do
        printf "%-30s %s\n" "$v" "$(docker volume inspect "$v" --format '{{.Mountpoint}}' | xargs du -sh 2>/dev/null | cut -f1)"
    done
}

# Show published port mappings for all running containers
dports() {
    docker ps --format 'table {{.Names}}\t{{.Ports}}'
}

# Rollout-restart a picked deployment
krestart() {
    _sharmory_need fzf || return 1
    local dep
    dep=$(kubectl get deployments -o name | fzf --prompt="deployment> " | sed 's|deployment.apps/||')
    [ -z "$dep" ] && return 0
    kubectl rollout restart "deployment/$dep"
    kubectl rollout status "deployment/$dep"
}

# Scale a picked deployment to a given replica count
# Usage: kscale <replicas>
kscale() {
    if [ -z "$1" ]; then
        echo "Usage: kscale <replicas>"
        return 1
    fi
    _sharmory_need fzf || return 1
    local dep
    dep=$(kubectl get deployments -o name | fzf --prompt="deployment> " | sed 's|deployment.apps/||')
    [ -z "$dep" ] && return 0
    kubectl scale "deployment/$dep" --replicas="$1"
}

# Force-delete a picked (possibly stuck) pod
kdel() {
    _sharmory_need fzf || return 1
    local pod
    pod=$(kubectl get pods -o name | fzf --prompt="pod to delete> " | sed 's|pod/||')
    [ -z "$pod" ] && return 0
    kubectl delete pod "$pod" --grace-period=0 --force
}

# Decode and print the data of a picked secret
ksecret() {
    _sharmory_need fzf || return 1
    local sec
    sec=$(kubectl get secrets -o name | fzf --prompt="secret> " | sed 's|secret/||')
    [ -z "$sec" ] && return 0
    kubectl get secret "$sec" -o json | \
        python3 -c "import sys,json,base64; d=json.load(sys.stdin)['data']; [print(f'{k}: {base64.b64decode(v).decode(errors=\"replace\")}') for k,v in d.items()]" 2>/dev/null || \
        kubectl get secret "$sec" -o jsonpath='{.data}'
}

# Copy a file to/from a picked pod
# Usage: kcp <local-path> <pod-relative-path>
#        kcp --pull <pod-relative-path> <local-path>
kcp() {
    if [ -z "$1" ] || [ -z "$2" ]; then
        echo "Usage: kcp <local-path> <pod-relative-path>"
        echo "       kcp --pull <pod-relative-path> <local-path>"
        return 1
    fi
    _sharmory_need fzf || return 1
    local pod
    pod=$(kubectl get pods -o name | fzf --prompt="pod> " | sed 's|pod/||')
    [ -z "$pod" ] && return 0
    if [ "$1" = "--pull" ]; then
        kubectl cp "$pod:$2" "$3"
    else
        kubectl cp "$1" "$pod:$2"
    fi
}

#########################################################################
# 12b. RUBY
#########################################################################

# Uninstall old/duplicate gem versions, keeping only the latest of each
gemclean() {
    gem cleanup
}

# Fuzzy-pick and switch the active Ruby version (rbenv/rvm/asdf aware)
rbver() {
    _sharmory_need fzf || return 1
    if command -v rbenv >/dev/null 2>&1; then
        local v
        v=$(rbenv versions --bare | fzf --prompt="ruby version> ")
        [ -z "$v" ] && return 0
        rbenv local "$v"
    elif command -v rvm >/dev/null 2>&1; then
        local v
        v=$(rvm list strings | fzf --prompt="ruby version> ")
        [ -z "$v" ] && return 0
        rvm use "$v"
    else
        echo "No rbenv or rvm found"
        return 1
    fi
}

# List outdated gems from the current Gemfile.lock
rboutdated() {
    bundle outdated
}

# Re-run only the last-failed RSpec examples
rspecf() {
    bundle exec rspec --only-failures "$@"
}

#########################################################################
# 12c. JAVA
#########################################################################

# Report size of the local Maven repository cache
m2size() {
    local p="${HOME}/.m2/repository"
    [ -d "$p" ] || { echo "~/.m2/repository not found"; return 0; }
    du -sh "$p" 2>/dev/null
}

# Report size of the local Gradle cache
gradlesize() {
    local p="${HOME}/.gradle/caches"
    [ -d "$p" ] || { echo "~/.gradle/caches not found"; return 0; }
    du -sh "$p" 2>/dev/null
}

# Inspect a jar's manifest and top-level contents
# Usage: jarinfo <path-to-jar>
jarinfo() {
    if [ -z "$1" ]; then
        echo "Usage: jarinfo <path-to-jar>"
        return 1
    fi
    echo "--- Manifest ---"
    unzip -p "$1" META-INF/MANIFEST.MF 2>/dev/null
    echo "--- Contents ---"
    unzip -l "$1"
}

# Fuzzy-pick and switch JAVA_HOME (jenv/sdkman aware)
javaver() {
    _sharmory_need fzf || return 1
    if command -v jenv >/dev/null 2>&1; then
        local v
        v=$(jenv versions --bare | fzf --prompt="java version> ")
        [ -z "$v" ] && return 0
        jenv local "$v"
    elif [ -d "$HOME/.sdkman/candidates/java" ]; then
        local v
        v=$(ls "$HOME/.sdkman/candidates/java" | fzf --prompt="java version> ")
        [ -z "$v" ] && return 0
        export JAVA_HOME="$HOME/.sdkman/candidates/java/$v"
        echo "JAVA_HOME set to $JAVA_HOME"
    else
        echo "No jenv or sdkman found"
        return 1
    fi
}

# Print the Maven dependency tree for the current project
mvntree() {
    mvn dependency:tree
}

#########################################################################
# 12d. DATABASE
#########################################################################

# Connect to Postgres using PG* env vars (or defaults)
pgc() {
    local host="${PGHOST:-localhost}" port="${PGPORT:-5432}" db="${PGDATABASE:-postgres}" user="${PGUSER:-postgres}"
    psql -h "$host" -p "$port" -U "$user" -d "$db"
}

# Connect to MySQL using MYSQL_* env vars (or defaults)
myc() {
    local host="${MYSQL_HOST:-localhost}" port="${MYSQL_PORT:-3306}" user="${MYSQL_USER:-root}" db="${MYSQL_DATABASE}"
    mysql -h "$host" -P "$port" -u "$user" -p "$db"
}

# Connect to Redis using REDIS_* env vars
redisc() {
    local host="${REDIS_HOST:-localhost}" port="${REDIS_PORT:-6379}"
    redis-cli -h "$host" -p "$port"
}

# Dump the current Postgres database to a timestamped .sql file
# Usage: pgdump <database>
pgdump() {
    local db="${1:-$PGDATABASE}"
    if [ -z "$db" ]; then
        echo "Usage: pgdump <database>"
        return 1
    fi
    local file="${db}_$(date +%Y%m%d_%H%M%S).sql"
    pg_dump "$db" > "$file"
    echo "Dumped to $file"
}

# Port-forward to a picked k8s service and print a ready-to-use connect hint
# Usage: dbforward <local-port> <remote-port>
dbforward() {
    if [ -z "$1" ] || [ -z "$2" ]; then
        echo "Usage: dbforward <local-port> <remote-port>"
        return 1
    fi
    _sharmory_need fzf || return 1
    _sharmory_need kubectl || return 1
    local svc
    svc=$(kubectl get svc -o name | fzf --prompt="service> " | sed 's|service/||')
    [ -z "$svc" ] && return 0
    echo "Forwarding localhost:$1 -> svc/$svc:$2 (Ctrl-C to stop)"
    kubectl port-forward "svc/$svc" "$1:$2"
}

#########################################################################
# 12e. GENERAL DEV
#########################################################################

# Serve the current directory over HTTP
# Usage: serve [port]
serve() {
    local port="${1:-8000}"
    if command -v python3 >/dev/null 2>&1; then
        echo "Serving $(pwd) on http://localhost:$port"
        python3 -m http.server "$port"
    else
        npx --yes serve -l "$port" .
    fi
}

# Find TODO/FIXME/HACK/XXX comments across the codebase
# Usage: todogrep [dir]
todogrep() {
    local dir="${1:-.}"
    grep -rn --color=always -E "(TODO|FIXME|HACK|XXX)" "$dir" \
        --exclude-dir={.git,node_modules,vendor,.venv,dist,build}
}

# Convert a number between hex, decimal, octal, and binary
# Usage: basec <number>
basec() {
    if [ -z "$1" ]; then
        echo "Usage: basec <number>"
        return 1
    fi
    local n="$1" dec
    if [[ "$n" == 0x* || "$n" == 0X* ]]; then
        dec=$(( 16#${n#0x} ))
    elif [[ "$n" == 0b* || "$n" == 0B* ]]; then
        dec=$(( 2#${n#0b} ))
    elif [[ "$n" == 0o* || "$n" == 0O* ]]; then
        dec=$(( 8#${n#0o} ))
    else
        dec=$(( 10#$n ))
    fi
    printf "Dec: %d\nHex: 0x%x\nOct: 0o%o\nBin: " "$dec" "$dec" "$dec"
    echo "obase=2;$dec" | bc
}

# Convert a hex color to RGB (or RGB to hex)
# Usage: colorconv <#rrggbb>  |  colorconv <r> <g> <b>
colorconv() {
    if [ -z "$1" ]; then
        echo "Usage: colorconv <#rrggbb>  |  colorconv <r> <g> <b>"
        return 1
    fi
    if [[ "$1" == \#* ]]; then
        local hex="${1#\#}"
        printf "RGB: %d, %d, %d\n" "0x${hex:0:2}" "0x${hex:2:2}" "0x${hex:4:2}"
    else
        printf "Hex: #%02x%02x%02x\n" "$1" "$2" "$3"
    fi
}

# Open a quick ngrok tunnel to a local port
# Usage: tunnel <port>
tunnel() {
    if [ -z "$1" ]; then
        echo "Usage: tunnel <port>"
        return 1
    fi
    _sharmory_need ngrok || return 1
    ngrok http "$1"
}

# Time N runs of a command and report min/max/avg
# Usage: bench <runs> <command...>
bench() {
    if [ -z "$1" ] || [ -z "$2" ]; then
        echo "Usage: bench <runs> <command...>"
        return 1
    fi
    local runs="$1"; shift
    local i elapsed total=0 min="" max=""
    for (( i = 1; i <= runs; i++ )); do
        local start end
        start=$(date +%s%N)
        "$@" >/dev/null 2>&1
        end=$(date +%s%N)
        elapsed=$(echo "scale=3; ($end - $start) / 1000000000" | bc)
        total=$(echo "$total + $elapsed" | bc)
        [ -z "$min" ] && min="$elapsed"
        [ -z "$max" ] && max="$elapsed"
        (( $(echo "$elapsed < $min" | bc -l) )) && min="$elapsed"
        (( $(echo "$elapsed > $max" | bc -l) )) && max="$elapsed"
        printf "Run %d: %.3fs\n" "$i" "$elapsed"
    done
    printf "\navg: %.3fs  min: %.3fs  max: %.3fs\n" \
        "$(echo "scale=3; $total / $runs" | bc)" "$min" "$max"
}

# Recursively diff two directories, summarizing added/removed/changed files
# Usage: diffdir <dir-a> <dir-b>
diffdir() {
    if [ -z "$1" ] || [ -z "$2" ]; then
        echo "Usage: diffdir <dir-a> <dir-b>"
        return 1
    fi
    diff -rq "$1" "$2"
}

# Open $EDITOR at a specific file and line
# Usage: openat <file>:<line>  |  openat <file> <line>
openat() {
    if [ -z "$1" ]; then
        echo "Usage: openat <file>[:<line>]  |  openat <file> <line>"
        return 1
    fi
    local file line
    if [[ "$1" == *:* ]]; then
        file="${1%%:*}"
        line="${1##*:}"
    else
        file="$1"
        line="${2:-1}"
    fi
    "${EDITOR:-vi}" "+$line" "$file"
}

# Fuzzy-manage git worktrees: add, switch, or remove
# Usage: worktree add <branch> [path]  |  worktree switch  |  worktree remove
worktree() {
    case "$1" in
        add)
            [ -z "$2" ] && { echo "Usage: worktree add <branch> [path]"; return 1; }
            local path="${3:-../$2}"
            git worktree add "$path" "$2"
            ;;
        switch)
            _sharmory_need fzf || return 1
            local wt
            wt=$(git worktree list | fzf --prompt="worktree> " | awk '{print $1}')
            [ -z "$wt" ] && return 0
            cd "$wt" || return 1
            ;;
        remove)
            _sharmory_need fzf || return 1
            local wt
            wt=$(git worktree list | fzf --prompt="remove worktree> " | awk '{print $1}')
            [ -z "$wt" ] && return 0
            git worktree remove "$wt"
            ;;
        *)
            echo "Usage: worktree <add|switch|remove> [args...]"
            return 1
            ;;
    esac
}

# Generate a LICENSE file in the current directory
# Usage: licensegen <mit|apache2> [author] [year]
licensegen() {
    local kind="${1:-mit}"
    local author="${2:-$(git config user.name 2>/dev/null || echo 'Your Name')}"
    local year="${3:-$(date +%Y)}"
    case "$kind" in
        mit)
            printf "MIT License\n\nCopyright (c) %s %s\n\nPermission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the \"Software\"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:\n\nThe above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.\n\nTHE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.\n" "$year" "$author" > LICENSE
            ;;
        apache2)
            printf "Apache License 2.0\n\nCopyright %s %s\n\nLicensed under the Apache License, Version 2.0 (the \"License\"); you may not use this file except in compliance with the License. You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0\n" "$year" "$author" > LICENSE
            ;;
        *)
            echo "Usage: licensegen <mit|apache2> [author] [year]"
            return 1
            ;;
    esac
    echo "LICENSE ($kind) written for $author, $year"
}

#########################################################################
# 12f. REACT / VITE
#########################################################################

# Scaffold a new Vite + React app, strip boilerplate, install deps, git init
# Usage: mkvite <app-name> [template]
mkvite() {
    if [ -z "$1" ]; then
        echo "Usage: mkvite <app-name> [template]"
        echo "Templates: react, react-ts, react-swc, react-swc-ts"
        return 1
    fi
    local name="$1" template="${2:-react-ts}"
    echo "Scaffolding $name (template: $template)..."
    npx --yes create-vite@latest "$name" --template "$template" || return 1
    cd "$name" || return 1
    rm -f src/assets/react.svg public/vite.svg 2>/dev/null
    if [ -f src/App.css ]; then : > src/App.css; fi
    if [ -f src/index.css ]; then
        cat > src/index.css <<'CSEOF'
:root {
  color-scheme: light dark;
}

body {
  margin: 0;
}
CSEOF
    fi
    echo "Installing dependencies..."
    npm install
    if [ ! -d .git ]; then
        git init -q
        git add -A
        git commit -q -m "chore: scaffold $name with Vite"
    fi
    echo "Done. cd $name is active. Run 'npm run dev' to start."
}

# Start the Vite dev server and open the browser
vitedev() {
    npm run dev -- --open
}

# Production build, then report the dist/ bundle size breakdown
vitebuild() {
    npm run build || return 1
    echo ""
    echo "--- Bundle sizes ---"
    du -sh dist/assets/* 2>/dev/null | sort -rh
    echo ""
    du -sh dist | awk '{print "Total: " $1}'
}

# Wipe node_modules + lockfile + dist, reinstall clean
viteclean() {
    echo "Removing node_modules, dist, and lockfile..."
    rm -rf node_modules dist package-lock.json
    npm install
}

# Scaffold a new React component with boilerplate (TS-aware)
# Usage: reactcomp <ComponentName> [dir]
reactcomp() {
    if [ -z "$1" ]; then
        echo "Usage: reactcomp <ComponentName> [dir]"
        return 1
    fi
    local name="$1" dir="${2:-src/components}" ext="jsx"
    [ -f "tsconfig.json" ] && ext="tsx"
    mkdir -p "$dir/$name"
    cat > "$dir/$name/$name.$ext" <<EOF
export function $name() {
  return (
    <div className="$name">
      $name
    </div>
  );
}
EOF
    local iext="js"
    [ "$ext" = "tsx" ] && iext="ts"
    echo "export { $name } from './$name';" > "$dir/$name/index.$iext"
    echo "Created $dir/$name/$name.$ext"
}

# Copy .env.example to .env if .env doesn't already exist
viteenv() {
    if [ -f .env ]; then
        echo ".env already exists, not overwriting"
        return 0
    fi
    if [ -f .env.example ]; then
        cp .env.example .env
        echo "Created .env from .env.example"
    else
        echo "No .env.example found"
        return 1
    fi
}

# Run ESLint + Prettier check + TypeScript typecheck in one pass (pre-push gate)
# Usage: vitelint [--fix]
vitelint() {
    local fix=""
    [ "$1" = "--fix" ] && fix="--fix"
    local ok=1
    echo "==> ESLint..."
    if command -v eslint &>/dev/null; then
        eslint $fix . || ok=0
    else
        npm run lint ${fix:+-- --fix} 2>/dev/null || ok=0
    fi
    echo "==> Prettier..."
    if command -v prettier &>/dev/null; then
        if [ -n "$fix" ]; then
            prettier --write . || ok=0
        else
            prettier --check . || ok=0
        fi
    else
        echo "  prettier not found — skipping"
    fi
    echo "==> TypeScript..."
    if [ -f tsconfig.json ]; then
        npx --no-install tsc --noEmit 2>/dev/null || npm exec -- tsc --noEmit || ok=0
    else
        echo "  No tsconfig.json — skipping tsc"
    fi
    if [ "$ok" -eq 1 ]; then
        echo "✔  vitelint passed"
    else
        echo "✖  vitelint found issues"
        return 1
    fi
}

# Scaffold a companion API folder (Express by default) alongside a Vite frontend
# Usage: mkviteapi [name] [--fastify]
mkviteapi() {
    local name="${1:-api}" framework="express"
    [ "$2" = "--fastify" ] && framework="fastify"
    if [ -d "$name" ]; then
        echo "Directory '$name' already exists"
        return 1
    fi
    mkdir -p "$name/src"
    cat > "$name/package.json" <<EOF
{
  "name": "$name",
  "version": "1.0.0",
  "main": "src/index.js",
  "scripts": {
    "dev": "node --watch src/index.js",
    "start": "node src/index.js"
  },
  "dependencies": {
    "$framework": "latest"
  }
}
EOF
    if [ "$framework" = "fastify" ]; then
        cat > "$name/src/index.js" <<'JSEOF'
import Fastify from 'fastify'
const app = Fastify({ logger: true })

app.get('/health', async () => ({ status: 'ok' }))

app.listen({ port: 3001, host: '0.0.0.0' })
JSEOF
    else
        cat > "$name/src/index.js" <<'JSEOF'
import express from 'express'
const app = express()
app.use(express.json())

app.get('/health', (_req, res) => res.json({ status: 'ok' }))

app.listen(3001, () => console.log('API listening on :3001'))
JSEOF
    fi
    cat > "$name/.env.example" <<'EOF'
PORT=3001
EOF
    echo "Scaffolded $framework API in ./$name/"
    echo "  cd $name && npm install && npm run dev"
}

#########################################################################
# 12g. CRON
#########################################################################

# List the current user's crontab, aligned and numbered for reference
cronlist() {
    if ! crontab -l >/dev/null 2>&1; then
        echo "No crontab for $(whoami)"
        return 0
    fi
    crontab -l | grep -v '^\s*#' | grep -v '^\s*$' | nl -ba -w2 -s'  '
}

# Append a new cron job
# Usage: cronadd "<schedule>" "<command>"
cronadd() {
    if [ -z "$1" ] || [ -z "$2" ]; then
        echo 'Usage: cronadd "<schedule>" "<command>"'
        echo 'Example: cronadd "0 3 * * *" "/home/user/scripts/backup.sh"'
        return 1
    fi
    (crontab -l 2>/dev/null; echo "$1 $2") | crontab -
    echo "Added: $1 $2"
}

# Fuzzy-pick and remove a line from the crontab
cronrm() {
    _sharmory_need fzf || return 1
    if ! crontab -l >/dev/null 2>&1; then
        echo "No crontab for $(whoami)"
        return 0
    fi
    local line
    line=$(crontab -l | grep -v '^\s*#' | grep -v '^\s*$' | fzf --prompt="remove cron job> ")
    [ -z "$line" ] && return 0
    crontab -l | grep -vF "$line" | crontab -
    echo "Removed: $line"
}

# Open the crontab in $EDITOR (thin wrapper around crontab -e)
cronedit() {
    EDITOR="${EDITOR:-vi}" crontab -e
}

# Translate a 5-field cron expression into a plain-English description
# Usage: cronhuman "<min> <hour> <dom> <month> <dow>"
cronhuman() {
    if [ -z "$1" ]; then
        echo 'Usage: cronhuman "<min> <hour> <dom> <month> <dow>"'
        return 1
    fi
    read -r min hour dom month dow <<< "$1"
    local desc=""
    local -a days=(Sun Mon Tue Wed Thu Fri Sat)

    if [ "$min" = "*" ] && [ "$hour" = "*" ]; then
        desc="every minute"
    elif [[ "$min" == */* ]] && [ "$hour" = "*" ]; then
        desc="every ${min#*/} minutes"
    elif [ "$hour" = "*" ]; then
        desc="at minute $min of every hour"
    elif [[ "$hour" == */* ]]; then
        desc="at minute $min, every ${hour#*/} hours"
    else
        local hh mm
        printf -v hh "%02d" "$hour"
        printf -v mm "%02d" "$min"
        desc="at $hh:$mm"
    fi

    [ "$dom" != "*" ] && desc="$desc, on day $dom of the month"
    [ "$month" != "*" ] && desc="$desc, in month $month"
    if [ "$dow" != "*" ]; then
        local idx=$(( dow + 1 ))
        desc="$desc, on ${days[$idx]:-day $dow}"
    fi

    echo "$1  →  $desc"
}

# Show the next N run times for a cron expression (requires python3 + croniter)
# Usage: cronnext "<schedule>" [count]
cronnext() {
    if [ -z "$1" ]; then
        echo 'Usage: cronnext "<schedule>" [count]'
        return 1
    fi
    local expr="$1" count="${2:-5}"
    python3 - "$expr" "$count" 2>/dev/null <<'EOF'
import sys
from croniter import croniter
from datetime import datetime
it = croniter(sys.argv[1], datetime.now())
for _ in range(int(sys.argv[2])):
    print(it.get_next(datetime))
EOF
    [[ ${PIPESTATUS[0]:-$?} -ne 0 ]] && echo "Requires python3 with 'croniter' installed (pip install croniter)"
    return 0
}

#########################################################################
# 12h. API TOOLS
#########################################################################

# Poll an endpoint repeatedly, showing status code and response time each hit
# Usage: apiwatch <url> [interval-seconds]
apiwatch() {
    if [ -z "$1" ]; then
        echo "Usage: apiwatch <url> [interval-seconds]"
        return 1
    fi
    local url="$1" interval="${2:-2}"
    while true; do
        local result
        result=$(curl -s -o /dev/null -w "%{http_code} %{time_total}s" "$url")
        printf "[%s] %s\n" "$(date +%H:%M:%S)" "$result"
        sleep "$interval"
    done
}

# Spin up a tiny local mock JSON API server from a file
# Usage: apimock <file.json> [port]
apimock() {
    if [ -z "$1" ]; then
        echo "Usage: apimock <file.json> [port]"
        return 1
    fi
    _sharmory_need npx || return 1
    local port="${2:-3001}"
    echo "Serving mock API from $1 on http://localhost:$port"
    npx --yes json-server --watch "$1" --port "$port"
}

# Diff two JSON API responses (from URLs or files)
# Usage: apidiff <url-or-file-a> <url-or-file-b>
apidiff() {
    if [ -z "$1" ] || [ -z "$2" ]; then
        echo "Usage: apidiff <url-or-file-a> <url-or-file-b>"
        return 1
    fi
    _sharmory_need jq || return 1
    local a b
    a=$([ -f "$1" ] && cat "$1" || curl -s "$1")
    b=$([ -f "$2" ] && cat "$2" || curl -s "$2")
    diff <(echo "$a" | jq -S .) <(echo "$b" | jq -S .)
}

# Detailed curl timing breakdown: DNS, connect, TLS, TTFB, total
# Usage: curltime <url>
curltime() {
    if [ -z "$1" ]; then
        echo "Usage: curltime <url>"
        return 1
    fi
    curl -s -o /dev/null -w "\
DNS lookup:    %{time_namelookup}s
TCP connect:   %{time_connect}s
TLS handshake: %{time_appconnect}s
Time to first byte: %{time_starttransfer}s
Total:         %{time_total}s
HTTP status:   %{http_code}\n" "$1"
}

# Validate and pretty-print an OpenAPI/Swagger spec
# Usage: openapipp <spec-file.json|yaml>
openapipp() {
    if [ -z "$1" ]; then
        echo "Usage: openapipp <spec-file>"
        return 1
    fi
    _sharmory_need npx || return 1
    npx --yes @redocly/cli lint "$1"
}

#########################################################################
# 12i. ENV TOOLS
#########################################################################

# Generate a .env.example from a real .env, stripping values but keeping keys
# Usage: envgen [source-file] [output-file]
envgen() {
    local src="${1:-.env}" out="${2:-.env.example}"
    if [ ! -f "$src" ]; then
        echo "No $src found"
        return 1
    fi
    grep -v '^\s*#' "$src" | grep -v '^\s*$' | sed 's/=.*/=/' > "$out"
    echo "Wrote $out from $src"
}

# Verify a list of required env vars are set; exits non-zero and lists missing ones
# Usage: envrequire VAR1 VAR2 VAR3...
envrequire() {
    if [ -z "$1" ]; then
        echo "Usage: envrequire VAR1 VAR2 ..."
        return 1
    fi
    local missing=()
    for var in "$@"; do
        [ -z "${(P)var}" ] && missing+=("$var")
    done
    if [ ${#missing[@]} -eq 0 ]; then
        echo "All required env vars are set"
        return 0
    else
        echo "Missing: ${missing[*]}"
        return 1
    fi
}

# Print export statements for a .env file (for copy-paste into a remote shell)
# Usage: envexport [file]
envexport() {
    local file="${1:-.env}"
    if [ ! -f "$file" ]; then
        echo "No $file found"
        return 1
    fi
    grep -v '^\s*#' "$file" | grep -v '^\s*$' | while IFS='=' read -r key val; do
        echo "export $key='$val'"
    done
}

# Print a .env file with likely secret values masked
# Usage: envmask [file]
envmask() {
    local file="${1:-.env}"
    if [ ! -f "$file" ]; then
        echo "No $file found"
        return 1
    fi
    grep -v '^\s*#' "$file" | grep -v '^\s*$' | while IFS='=' read -r key val; do
        if echo "$key" | grep -qiE 'key|secret|token|password|pass|auth|credential'; then
            printf "%s=%s\n" "$key" "${val:0:2}****${val: -2}"
        else
            printf "%s=%s\n" "$key" "$val"
        fi
    done
}

# Compare .env against .env.example and report missing/extra keys
# Usage: envsync [env-file] [example-file]
envsync() {
    local env="${1:-.env}" example="${2:-.env.example}"
    if [ ! -f "$env" ] || [ ! -f "$example" ]; then
        echo "Need both $env and $example to exist"
        return 1
    fi
    local env_keys example_keys
    env_keys=$(grep -v '^\s*#' "$env" | grep -v '^\s*$' | cut -d= -f1 | sort)
    example_keys=$(grep -v '^\s*#' "$example" | grep -v '^\s*$' | cut -d= -f1 | sort)
    echo "--- In $example but missing from $env ---"
    comm -23 <(echo "$example_keys") <(echo "$env_keys")
    echo "--- In $env but not in $example ---"
    comm -13 <(echo "$example_keys") <(echo "$env_keys")
}

