#########################################################################
# 3. DOCKER & KUBERNETES
#########################################################################

# Force stop and remove a container by name or ID
# Usage: dockernuke <container-name-or-id>
function dockernuke {
    param([Parameter(Mandatory)][string]$Container)
    docker stop $Container 2>$null
    docker rm -f $Container 2>$null
    Write-Host "Removed: $Container"
}

# List dangling Docker images and offer to remove them
function dockerclean-images {
    $dangling = docker images -f "dangling=true" -q
    if (-not $dangling) {
        Write-Host "No dangling images."
        return
    }
    docker images -f "dangling=true"
    $confirm = Read-Host "Remove these images? (y/N)"
    if ($confirm -eq "y") { docker rmi $dangling }
}

# Remove all unused Docker data (containers, images, networks, build cache)
function dclean {
    docker system prune -af
}

# Tail logs (with timestamps) for a given container
# Usage: dockerlogs <container-name-or-id>
function dockerlogs {
    param([Parameter(Mandatory)][string]$Container)
    docker logs -f --timestamps $Container
}

# Show human-readable sizes of local Docker images
function dockersizes {
    docker images --format "{{.Repository}}:{{.Tag}}`t{{.Size}}"
}

# Interactively pick a local Docker image via fzf; run, inspect, or remove it
# Usage: dimages
function dimages {
    if (-not (Test-SharmoryDependency fzf)) { return }
    $selection = docker images --format "{{.Repository}}:{{.Tag}}`t{{.Size}}`t{{.ID}}" |
        fzf --prompt="image> " --header="Enter to act on image"
    if (-not $selection) { return }
    $image = ($selection -split '\s+')[0]
    Write-Host "Image: $image"
    $action = Read-Host "Action: (r)un shell  (i)nspect  (d)elete  [r/i/d]"
    switch ($action) {
        "r" { docker run --rm -it $image sh }
        "i" {
            $out = docker inspect $image
            try { $out | ConvertFrom-Json | ConvertTo-Json -Depth 10 } catch { $out }
        }
        "d" {
            $confirm = Read-Host "Delete $image? (y/N)"
            if ($confirm -eq "y") { docker rmi $image } else { Write-Host "Cancelled." }
        }
        default { Write-Host "Aborted." }
    }
}

# Show which pods are consuming the most CPU/memory (requires metrics-server)
# Usage: ktop [cpu|memory]
function ktop {
    param([string]$SortBy = "cpu")
    kubectl top pods "--sort-by=$SortBy"
}

# Describe events for the current namespace, most recent last
function kevents {
    kubectl get events --sort-by='.lastTimestamp'
}

# Print all environment variables of a running container
# Usage: denv <container-name-or-id>
function denv {
    param([Parameter(Mandatory)][string]$Container)
    docker inspect --format='{{range .Config.Env}}{{println .}}{{end}}' $Container
}

# Build a Docker image; tag defaults to the current directory name
# Usage: dbuild [tag]
function dbuild {
    param([string]$Tag = (Split-Path (Get-Location) -Leaf))
    Write-Host "Building image: $Tag"
    docker build -t $Tag .
}

# Set the current kubectl namespace
# Usage: kns <namespace>
function kns {
    param([Parameter(Mandatory)][string]$Namespace)
    kubectl config set-context --current --namespace=$Namespace
    Write-Host "Namespace set to: $Namespace"
}

# Describe a pod (fzf picker, or pass a name)
# Usage: kdesc [pod-name]
function kdesc {
    param([string]$Pod)
    if (-not $Pod) {
        if (-not (Test-SharmoryDependency fzf)) { return }
        $picked = kubectl get pods -o name | fzf --prompt="describe pod> "
        if (-not $picked) { return }
        $Pod = $picked -replace '^pod/', ''
    }
    kubectl describe pod $Pod
}

# Forward a local port to a pod
# Usage: kport <local-port> <pod-name> <remote-port>
function kport {
    param(
        [Parameter(Mandatory)][int]$LocalPort,
        [Parameter(Mandatory)][string]$Pod,
        [Parameter(Mandatory)][int]$RemotePort
    )
    Write-Host "Forwarding localhost:$LocalPort -> pod/$Pod`:$RemotePort (Ctrl-C to stop)"
    kubectl port-forward "pod/$Pod" "${LocalPort}:${RemotePort}"
}

# Interactively pick a running container via fzf and open a shell inside it
function dsh {
    if (-not (Test-SharmoryDependency fzf)) { return }
    $cid = docker ps --format "{{.ID}}`t{{.Names}}`t{{.Image}}" |
        fzf --prompt="container> " |
        ForEach-Object { ($_ -split "`t")[0] }
    if (-not $cid) { return }
    docker exec -it $cid sh -c "command -v bash >/dev/null && exec bash || exec sh"
}

# Interactively pick a kubectl context and namespace via fzf, and switch to them
function k8sctx {
    if (-not (Test-SharmoryDependency fzf)) { return }
    if (-not (Test-SharmoryDependency kubectl)) { return }
    $ctx = kubectl config get-contexts -o name | fzf --prompt="context> "
    if (-not $ctx) { return }
    kubectl config use-context $ctx
    $ns = kubectl get ns -o name |
        ForEach-Object { $_ -replace '^namespace/', '' } |
        fzf --prompt="namespace> "
    if (-not $ns) { return }
    kubectl config set-context --current --namespace=$ns
    Write-Host "Switched to context '$ctx', namespace '$ns'"
}

# Interactively pick a pod via fzf and stream its logs
function klogs {
    if (-not (Test-SharmoryDependency fzf)) { return }
    $pod = kubectl get pods -o name |
        fzf --prompt="pod> " |
        ForEach-Object { $_ -replace '^pod/', '' }
    if (-not $pod) { return }
    kubectl logs -f $pod @args
}

# Interactively pick a pod via fzf and exec a shell into it
function kexec {
    if (-not (Test-SharmoryDependency fzf)) { return }
    $pod = kubectl get pods -o name |
        fzf --prompt="pod> " |
        ForEach-Object { $_ -replace '^pod/', '' }
    if (-not $pod) { return }
    kubectl exec -it $pod -- sh -c "command -v bash >/dev/null && exec bash || exec sh"
}

# One-shot resource usage snapshot for all running containers
function dstats {
    docker stats --no-stream --format "table {{.Name}}`t{{.CPUPerc}}`t{{.MemUsage}}`t{{.NetIO}}"
}

# Bring up docker-compose services in the background
function dcup {
    docker compose up -d @args
}

# Tear down docker-compose services
function dcdown {
    docker compose down @args
}

# Show health status of all containers that define a healthcheck
function dhealth {
    docker ps --format "{{.Names}}" | ForEach-Object {
        $status = docker inspect --format='{{if .State.Health}}{{.State.Health.Status}}{{else}}no-healthcheck{{end}}' $_
        "{0,-30} {1}" -f $_, $status
    }
}

# Human-readable sizes of local Docker volumes
function dvols {
    docker system df -v --format "{{.Name}}`t{{.Size}}"
}

# Show published port mappings for all running containers
function dports {
    docker ps --format "table {{.Names}}`t{{.Ports}}"
}

# Rollout-restart a picked deployment
function krestart {
    if (-not (Test-SharmoryDependency fzf)) { return }
    $dep = kubectl get deployments -o name | fzf --prompt="deployment> " |
        ForEach-Object { $_ -replace '^deployment.apps/', '' }
    if (-not $dep) { return }
    kubectl rollout restart "deployment/$dep"
    kubectl rollout status "deployment/$dep"
}

# Scale a picked deployment to a given replica count
# Usage: kscale <replicas>
function kscale {
    param([Parameter(Mandatory)][int]$Replicas)
    if (-not (Test-SharmoryDependency fzf)) { return }
    $dep = kubectl get deployments -o name | fzf --prompt="deployment> " |
        ForEach-Object { $_ -replace '^deployment.apps/', '' }
    if (-not $dep) { return }
    kubectl scale "deployment/$dep" --replicas=$Replicas
}

# Force-delete a picked (possibly stuck) pod
function kdel {
    if (-not (Test-SharmoryDependency fzf)) { return }
    $pod = kubectl get pods -o name | fzf --prompt="pod to delete> " |
        ForEach-Object { $_ -replace '^pod/', '' }
    if (-not $pod) { return }
    kubectl delete pod $pod --grace-period=0 --force
}

# Decode and print the data of a picked secret
function ksecret {
    if (-not (Test-SharmoryDependency fzf)) { return }
    $sec = kubectl get secrets -o name | fzf --prompt="secret> " |
        ForEach-Object { $_ -replace '^secret/', '' }
    if (-not $sec) { return }
    $data = (kubectl get secret $sec -o json | ConvertFrom-Json).data
    $data.PSObject.Properties | ForEach-Object {
        $decoded = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($_.Value))
        Write-Host "$($_.Name): $decoded"
    }
}

# Copy a file to/from a picked pod
# Usage: kcp <source> <destination>   (-Pull copies pod:source -> destination)
function kcp {
    param(
        [switch]$Pull,
        [Parameter(Mandatory, Position=0)][string]$Source,
        [Parameter(Mandatory, Position=1)][string]$Destination
    )
    if (-not (Test-SharmoryDependency fzf)) { return }
    $pod = kubectl get pods -o name | fzf --prompt="pod> " |
        ForEach-Object { $_ -replace '^pod/', '' }
    if (-not $pod) { return }
    if ($Pull) {
        kubectl cp "${pod}:$Source" $Destination
    } else {
        kubectl cp $Source "${pod}:$Destination"
    }
}

#########################################################################
# 12b. RUBY
#########################################################################

# Uninstall old/duplicate gem versions, keeping only the latest of each
function gemclean {
    gem cleanup
}

# Fuzzy-pick and switch the active Ruby version (rbenv/rvm aware)
function rbver {
    if (-not (Test-SharmoryDependency fzf)) { return }
    if (Get-Command rbenv -ErrorAction SilentlyContinue) {
        $v = rbenv versions --bare | fzf --prompt="ruby version> "
        if (-not $v) { return }
        rbenv local $v
    } else {
        Write-Host "No rbenv found"
    }
}

# List outdated gems from the current Gemfile.lock
function rboutdated {
    bundle outdated
}

# Re-run only the last-failed RSpec examples
function rspecf {
    bundle exec rspec --only-failures @args
}

#########################################################################
# 12c. JAVA
#########################################################################

# Report size of the local Maven repository cache
function m2size {
    $path = "$HOME\.m2\repository"
    if (-not (Test-Path $path)) { Write-Host "~/.m2/repository not found"; return }
    $size = (Get-ChildItem $path -Recurse -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
    "{0:N2} MB" -f ($size / 1MB)
}

# Report size of the local Gradle cache
function gradlesize {
    $path = "$HOME\.gradle\caches"
    if (-not (Test-Path $path)) { Write-Host "~/.gradle/caches not found"; return }
    $size = (Get-ChildItem $path -Recurse -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
    "{0:N2} MB" -f ($size / 1MB)
}

# Inspect a jar's manifest and top-level contents
# Usage: jarinfo <path-to-jar>
function jarinfo {
    param([Parameter(Mandatory)][string]$JarPath)
    Write-Host "--- Manifest ---"
    $tmpDir = Join-Path $env:TEMP ("jarinfo-" + [guid]::NewGuid().ToString("N").Substring(0,8))
    New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null
    try {
        jar xf $JarPath META-INF/MANIFEST.MF 2>$null
        $mf = Join-Path $tmpDir "META-INF\MANIFEST.MF"
        if (Test-Path $mf) { Get-Content $mf }
    } finally {
        Remove-Item -Recurse -Force $tmpDir -ErrorAction SilentlyContinue
    }
    Write-Host "--- Contents ---"
    jar tf $JarPath
}

# Fuzzy-pick and switch JAVA_HOME (jenv aware)
function javaver {
    if (-not (Test-SharmoryDependency fzf)) { return }
    if (Get-Command jenv -ErrorAction SilentlyContinue) {
        $v = jenv versions --bare | fzf --prompt="java version> "
        if (-not $v) { return }
        jenv local $v
    } else {
        Write-Host "No jenv found"
    }
}

# Print the Maven dependency tree for the current project
function mvntree {
    mvn dependency:tree
}

#########################################################################
# 12d. DATABASE
#########################################################################

# Connect to Postgres using PG* env vars (or defaults)
function pgc {
    $h = if ($env:PGHOST) { $env:PGHOST } else { "localhost" }
    $p = if ($env:PGPORT) { $env:PGPORT } else { "5432" }
    $d = if ($env:PGDATABASE) { $env:PGDATABASE } else { "postgres" }
    $u = if ($env:PGUSER) { $env:PGUSER } else { "postgres" }
    psql -h $h -p $p -U $u -d $d
}

# Connect to MySQL using MYSQL_* env vars (or defaults)
function myc {
    $h = if ($env:MYSQL_HOST) { $env:MYSQL_HOST } else { "localhost" }
    $p = if ($env:MYSQL_PORT) { $env:MYSQL_PORT } else { "3306" }
    $u = if ($env:MYSQL_USER) { $env:MYSQL_USER } else { "root" }
    mysql -h $h -P $p -u $u -p $env:MYSQL_DATABASE
}

# Connect to Redis using REDIS_* env vars
function redisc {
    $h = if ($env:REDIS_HOST) { $env:REDIS_HOST } else { "localhost" }
    $p = if ($env:REDIS_PORT) { $env:REDIS_PORT } else { "6379" }
    redis-cli -h $h -p $p
}

# Dump a Postgres database to a timestamped .sql file
# Usage: pgdump <database>
function pgdump {
    param([Parameter(Mandatory)][string]$Database)
    $file = "${Database}_$(Get-Date -Format 'yyyyMMdd_HHmmss').sql"
    pg_dump $Database > $file
    Write-Host "Dumped to $file"
}

# Port-forward to a picked k8s service and print a ready-to-use connect hint
# Usage: dbforward <local-port> <remote-port>
function dbforward {
    param(
        [Parameter(Mandatory)][int]$LocalPort,
        [Parameter(Mandatory)][int]$RemotePort
    )
    if (-not (Test-SharmoryDependency fzf)) { return }
    if (-not (Test-SharmoryDependency kubectl)) { return }
    $svc = kubectl get svc -o name | fzf --prompt="service> " |
        ForEach-Object { $_ -replace '^service/', '' }
    if (-not $svc) { return }
    Write-Host "Forwarding localhost:$LocalPort -> svc/$svc`:$RemotePort (Ctrl-C to stop)"
    kubectl port-forward "svc/$svc" "${LocalPort}:${RemotePort}"
}

#########################################################################
# 12e. GENERAL DEV
#########################################################################

# Serve the current directory over HTTP
# Usage: serve [port]
function serve {
    param([int]$Port = 8000)
    if (Get-Command python -ErrorAction SilentlyContinue) {
        Write-Host "Serving $(Get-Location) on http://localhost:$Port"
        python -m http.server $Port
    } else {
        npx --yes serve -l $Port .
    }
}

# Find TODO/FIXME/HACK/XXX comments across the codebase
# Usage: todogrep [path]
function todogrep {
    param([string]$Path = ".")
    Get-ChildItem -Path $Path -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch '\\(\.git|node_modules|vendor|\.venv|dist|build)\\' } |
        Select-String -Pattern "TODO|FIXME|HACK|XXX"
}

# Convert a number between hex, decimal, octal, and binary
# Usage: basec <number>
function basec {
    param([Parameter(Mandatory)][string]$Number)
    $dec = if ($Number -match '^0x') { [Convert]::ToInt64($Number.Substring(2), 16) }
           elseif ($Number -match '^0b') { [Convert]::ToInt64($Number.Substring(2), 2) }
           elseif ($Number -match '^0o') { [Convert]::ToInt64($Number.Substring(2), 8) }
           else { [Convert]::ToInt64($Number, 10) }
    "Dec: $dec"
    "Hex: 0x{0:x}" -f $dec
    "Oct: 0o{0}" -f [Convert]::ToString($dec, 8)
    "Bin: {0}" -f [Convert]::ToString($dec, 2)
}

# Convert a hex color to RGB (or RGB to hex)
# Usage: colorconv <#rrggbb>  |  colorconv <r> <g> <b>
function colorconv {
    param(
        [Parameter(Mandatory, Position=0)][string]$First,
        [int]$G,
        [int]$B
    )
    if ($First -match '^#') {
        $h = $First.TrimStart('#')
        $r = [Convert]::ToInt32($h.Substring(0,2), 16)
        $g = [Convert]::ToInt32($h.Substring(2,2), 16)
        $b = [Convert]::ToInt32($h.Substring(4,2), 16)
        "RGB: $r, $g, $b"
    } else {
        "Hex: #{0:x2}{1:x2}{2:x2}" -f [int]$First, $G, $B
    }
}

# Open a quick ngrok tunnel to a local port
# Usage: tunnel <port>
function tunnel {
    param([Parameter(Mandatory)][int]$Port)
    if (-not (Test-SharmoryDependency ngrok)) { return }
    ngrok http $Port
}

# Time N runs of a command and report min/max/avg
# Usage: bench <runs> {scriptblock}
function bench {
    param(
        [Parameter(Mandatory)][int]$Runs,
        [Parameter(Mandatory, Position=1)][scriptblock]$Command
    )
    $times = @()
    for ($i = 1; $i -le $Runs; $i++) {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        & $Command | Out-Null
        $sw.Stop()
        $times += $sw.Elapsed.TotalSeconds
        "Run {0}: {1:N3}s" -f $i, $sw.Elapsed.TotalSeconds
    }
    "`navg: {0:N3}s  min: {1:N3}s  max: {2:N3}s" -f `
        ($times | Measure-Object -Average).Average,
        ($times | Measure-Object -Minimum).Minimum,
        ($times | Measure-Object -Maximum).Maximum
}

# Recursively diff two directories, summarizing added/removed/changed files
# Usage: diffdir <dir-a> <dir-b>
function diffdir {
    param(
        [Parameter(Mandatory)][string]$PathA,
        [Parameter(Mandatory)][string]$PathB
    )
    Compare-Object (Get-ChildItem -Recurse $PathA) (Get-ChildItem -Recurse $PathB) -Property Name
}

# Open $EDITOR at a specific file and line
# Usage: openat <file>[:<line>]  |  openat <file> <line>
function openat {
    param(
        [Parameter(Mandatory)][string]$File,
        [int]$Line = 1
    )
    if ($File -match '^(.+):(\d+)$') {
        $File = $matches[1]
        $Line = [int]$matches[2]
    }
    $editor = if ($env:EDITOR) { $env:EDITOR } else { "notepad" }
    & $editor "+$Line" $File
}

# Fuzzy-manage git worktrees: add, switch, or remove
# Usage: worktree <add|switch|remove> [branch] [path]
function worktree {
    param([string]$Action, [string]$Branch, [string]$Path)
    switch ($Action) {
        "add" {
            if (-not $Branch) { Write-Host "Usage: worktree add <branch> [path]"; return }
            $p = if ($Path) { $Path } else { "../$Branch" }
            git worktree add $p $Branch
        }
        "switch" {
            if (-not (Test-SharmoryDependency fzf)) { return }
            $wt = git worktree list | fzf --prompt="worktree> " |
                ForEach-Object { ($_ -split '\s+')[0] }
            if (-not $wt) { return }
            Set-Location $wt
        }
        "remove" {
            if (-not (Test-SharmoryDependency fzf)) { return }
            $wt = git worktree list | fzf --prompt="remove worktree> " |
                ForEach-Object { ($_ -split '\s+')[0] }
            if (-not $wt) { return }
            git worktree remove $wt
        }
        default { Write-Host "Usage: worktree <add|switch|remove> [args...]" }
    }
}

# Generate a LICENSE file in the current directory
# Usage: licensegen <mit|apache2> [author] [year]
function licensegen {
    param(
        [string]$Kind = "mit",
        [string]$Author = (git config user.name 2>$null),
        [string]$Year = (Get-Date -Format "yyyy")
    )
    if (-not $Author) { $Author = "Your Name" }
    switch ($Kind) {
        "mit" {
            "MIT License`n`nCopyright (c) $Year $Author`n`nPermission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the `"Software`"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:`n`nThe above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.`n`nTHE SOFTWARE IS PROVIDED `"AS IS`", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE." | Out-File LICENSE -Encoding utf8
        }
        "apache2" {
            "Apache License 2.0`n`nCopyright $Year $Author`n`nLicensed under the Apache License, Version 2.0 (the `"License`"); you may not use this file except in compliance with the License. You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0" | Out-File LICENSE -Encoding utf8
        }
        default { Write-Host "Usage: licensegen <mit|apache2> [author] [year]"; return }
    }
    Write-Host "LICENSE ($Kind) written for $Author, $Year"
}

#########################################################################
# 12f. REACT / VITE
#########################################################################

# Scaffold a new Vite + React app, strip boilerplate, install deps, git init
# Usage: mkvite <app-name> [template]
function mkvite {
    param(
        [Parameter(Mandatory)][string]$Name,
        [string]$Template = "react-ts"
    )
    Write-Host "Scaffolding $Name (template: $Template)..."
    npx --yes create-vite@latest $Name --template $Template
    if ($LASTEXITCODE -ne 0) { return }
    Set-Location $Name
    Remove-Item -Path "src/assets/react.svg", "public/vite.svg" -ErrorAction SilentlyContinue
    if (Test-Path "src/App.css") { Set-Content "src/App.css" "" }
    if (Test-Path "src/index.css") {
        @"
:root {
  color-scheme: light dark;
}

body {
  margin: 0;
}
"@ | Set-Content "src/index.css"
    }
    Write-Host "Installing dependencies..."
    npm install
    if (-not (Test-Path ".git")) {
        git init -q
        git add -A
        git commit -q -m "chore: scaffold $Name with Vite"
    }
    Write-Host "Done. Now in $Name. Run 'npm run dev' to start."
}

# Start the Vite dev server and open the browser
function vitedev {
    npm run dev -- --open
}

# Production build, then report the dist/ bundle size breakdown
function vitebuild {
    npm run build
    if ($LASTEXITCODE -ne 0) { return }
    Write-Host "`n--- Bundle sizes ---"
    Get-ChildItem "dist/assets" -File -ErrorAction SilentlyContinue |
        Sort-Object Length -Descending |
        ForEach-Object { "{0,10:N2} KB  {1}" -f ($_.Length / 1KB), $_.Name }
    $total = (Get-ChildItem "dist" -Recurse -File -ErrorAction SilentlyContinue |
        Measure-Object -Property Length -Sum).Sum
    "Total: {0:N2} MB" -f ($total / 1MB)
}

# Wipe node_modules + lockfile + dist, reinstall clean
function viteclean {
    Write-Host "Removing node_modules, dist, and lockfile..."
    Remove-Item -Recurse -Force node_modules, dist, package-lock.json -ErrorAction SilentlyContinue
    npm install
}

# Scaffold a new React component with boilerplate (TS-aware)
# Usage: reactcomp <ComponentName> [dir]
function reactcomp {
    param(
        [Parameter(Mandatory)][string]$Name,
        [string]$Dir = "src/components"
    )
    $target = Join-Path $Dir $Name
    New-Item -ItemType Directory -Path $target -Force | Out-Null
    $ext = if (Test-Path "tsconfig.json") { "tsx" } else { "jsx" }
    $indexExt = if ($ext -eq "tsx") { "ts" } else { "js" }
    @"
export function $Name() {
  return (
    <div className="$Name">
      $Name
    </div>
  );
}
"@ | Set-Content (Join-Path $target "$Name.$ext")
    "export { $Name } from './$Name';" | Set-Content (Join-Path $target "index.$indexExt")
    Write-Host "Created $target/$Name.$ext"
}

# Copy .env.example to .env if .env doesn't already exist
function viteenv {
    if (Test-Path ".env") {
        Write-Host ".env already exists, not overwriting"
        return
    }
    if (Test-Path ".env.example") {
        Copy-Item ".env.example" ".env"
        Write-Host "Created .env from .env.example"
    } else {
        Write-Host "No .env.example found"
    }
}

# Run ESLint + Prettier check + TypeScript typecheck in one pass (pre-push gate)
# Usage: vitelint [--fix]
function vitelint {
    param([string]$Mode = "")
    $fix = $Mode -eq "--fix"
    $ok = $true
    Write-Host "==> ESLint..."
    if (Get-Command eslint -ErrorAction SilentlyContinue) {
        if ($fix) { eslint --fix . } else { eslint . }
        if ($LASTEXITCODE -ne 0) { $ok = $false }
    } else {
        if ($fix) { npm run lint -- --fix 2>$null } else { npm run lint 2>$null }
        if ($LASTEXITCODE -ne 0) { $ok = $false }
    }
    Write-Host "==> Prettier..."
    if (Get-Command prettier -ErrorAction SilentlyContinue) {
        if ($fix) { prettier --write . } else { prettier --check . }
        if ($LASTEXITCODE -ne 0) { $ok = $false }
    } else {
        Write-Host "  prettier not found — skipping"
    }
    Write-Host "==> TypeScript..."
    if (Test-Path "tsconfig.json") {
        npm exec -- tsc --noEmit
        if ($LASTEXITCODE -ne 0) { $ok = $false }
    } else {
        Write-Host "  No tsconfig.json — skipping tsc"
    }
    if ($ok) {
        Write-Host "✔  vitelint passed"
    } else {
        Write-Host "✖  vitelint found issues"
        throw "vitelint failed"
    }
}

# Scaffold a companion API folder (Express by default) alongside a Vite frontend
# Usage: mkviteapi [name] [--fastify]
function mkviteapi {
    param(
        [string]$Name = "api",
        [string]$Framework = ""
    )
    $fw = if ($Framework -eq "--fastify") { "fastify" } else { "express" }
    if (Test-Path $Name) {
        Write-Host "Directory '$Name' already exists"
        return
    }
    New-Item -ItemType Directory -Force (Join-Path $Name "src") | Out-Null
    @"
{
  "name": "$Name",
  "version": "1.0.0",
  "main": "src/index.js",
  "scripts": {
    "dev": "node --watch src/index.js",
    "start": "node src/index.js"
  },
  "dependencies": {
    "$fw": "latest"
  }
}
"@ | Set-Content (Join-Path $Name "package.json")
    if ($fw -eq "fastify") {
        @"
import Fastify from 'fastify'
const app = Fastify({ logger: true })

app.get('/health', async () => ({ status: 'ok' }))

app.listen({ port: 3001, host: '0.0.0.0' })
"@ | Set-Content (Join-Path $Name "src/index.js")
    } else {
        @"
import express from 'express'
const app = express()
app.use(express.json())

app.get('/health', (_req, res) => res.json({ status: 'ok' }))

app.listen(3001, () => console.log('API listening on :3001'))
"@ | Set-Content (Join-Path $Name "src/index.js")
    }
    "PORT=3001" | Set-Content (Join-Path $Name ".env.example")
    Write-Host "Scaffolded $fw API in ./$Name/"
    Write-Host "  cd $Name && npm install && npm run dev"
}

#########################################################################
# 12g. CRON (mapped to Windows Task Scheduler under \Sharmory\ folder)
#########################################################################

# List scheduled tasks created under the Sharmory-managed folder
function cronlist {
    Get-ScheduledTask -TaskPath "\Sharmory\" -ErrorAction SilentlyContinue |
        Select-Object TaskName, State, @{N="Trigger";E={($_.Triggers | Out-String).Trim()}}
}

# Register a new scheduled task
# Usage: cronadd <name> <time HH:mm> <command>
function cronadd {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Time,
        [Parameter(Mandatory)][string]$Command
    )
    $action  = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-Command `"$Command`""
    $trigger = New-ScheduledTaskTrigger -Daily -At $Time
    Register-ScheduledTask -TaskName $Name -TaskPath "\Sharmory\" -Action $action -Trigger $trigger -Force
    Write-Host "Added scheduled task '$Name' at $Time"
}

# Fuzzy-pick and remove a Sharmory-managed scheduled task
function cronrm {
    if (-not (Test-SharmoryDependency "fzf")) { return }
    $task = Get-ScheduledTask -TaskPath "\Sharmory\" -ErrorAction SilentlyContinue |
        Select-Object -ExpandProperty TaskName |
        fzf --prompt="remove task> "
    if (-not $task) { return }
    Unregister-ScheduledTask -TaskName $task -TaskPath "\Sharmory\" -Confirm:$false
    Write-Host "Removed: $task"
}

# Open Task Scheduler GUI
function cronedit {
    taskschd.msc
}

# Translate a 5-field cron expression into a plain-English description
# Usage: cronhuman "<schedule>"
function cronhuman {
    param([Parameter(Mandatory)][string]$Schedule)
    $parts = $Schedule -split '\s+'
    $min, $hour, $dom, $month, $dow = $parts

    $desc = if ($min -eq "*" -and $hour -eq "*") {
        "every minute"
    } elseif ($min -match '^\*/(\d+)$' -and $hour -eq "*") {
        "every $($Matches[1]) minutes"
    } elseif ($hour -eq "*") {
        "at minute $min of every hour"
    } elseif ($hour -match '^\*/(\d+)$') {
        "at minute $min, every $($Matches[1]) hours"
    } else {
        "{0:D2}:{1:D2}" -f [int]$hour, [int]$min
    }

    if ($dom -ne "*") { $desc += ", on day $dom of the month" }
    if ($month -ne "*") { $desc += ", in month $month" }
    if ($dow -ne "*") {
        $days = @("Sun","Mon","Tue","Wed","Thu","Fri","Sat")
        $dayName = if ($dow -match '^\d+$' -and [int]$dow -lt 7) { $days[[int]$dow] } else { "day $dow" }
        $desc += ", on $dayName"
    }

    "$Schedule  ->  $desc"
}

# Show the next N run times for a cron expression (requires python + croniter)
# Usage: cronnext <schedule> [count]
function cronnext {
    param(
        [Parameter(Mandatory)][string]$Schedule,
        [int]$Count = 5
    )
    $script = @'
import sys
from croniter import croniter
from datetime import datetime
it = croniter(sys.argv[1], datetime.now())
for _ in range(int(sys.argv[2])):
    print(it.get_next(datetime))
'@
    try {
        $script | python3 - $Schedule $Count
    } catch {
        Write-Host "Requires python3 with 'croniter' installed (pip install croniter)"
    }
}

#########################################################################
# 12h. API TOOLS
#########################################################################

# Poll an endpoint repeatedly, showing status code and response time each hit
function apiwatch {
    param(
        [Parameter(Mandatory)][string]$Url,
        [int]$Interval = 2
    )
    while ($true) {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        try {
            $resp = Invoke-WebRequest -Uri $Url -UseBasicParsing -ErrorAction Stop
            $code = $resp.StatusCode
        } catch {
            $code = if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { 0 }
        }
        $sw.Stop()
        "[{0}] {1} {2:N3}s" -f (Get-Date -Format "HH:mm:ss"), $code, $sw.Elapsed.TotalSeconds
        Start-Sleep -Seconds $Interval
    }
}

# Spin up a tiny local mock JSON API server from a file
function apimock {
    param(
        [Parameter(Mandatory)][string]$File,
        [int]$Port = 3001
    )
    Write-Host "Serving mock API from $File on http://localhost:$Port"
    npx --yes json-server --watch $File --port $Port
}

# Diff two JSON API responses (from URLs or files)
function apidiff {
    param(
        [Parameter(Mandatory)][string]$A,
        [Parameter(Mandatory)][string]$B
    )
    $ja = if (Test-Path $A) { Get-Content $A -Raw } else { (Invoke-WebRequest $A -UseBasicParsing).Content }
    $jb = if (Test-Path $B) { Get-Content $B -Raw } else { (Invoke-WebRequest $B -UseBasicParsing).Content }
    $oa = $ja | ConvertFrom-Json | ConvertTo-Json -Depth 20
    $ob = $jb | ConvertFrom-Json | ConvertTo-Json -Depth 20
    Compare-Object ($oa -split "`n") ($ob -split "`n")
}

# Detailed HTTP timing breakdown
function curltime {
    param([Parameter(Mandatory)][string]$Url)
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $resp = Invoke-WebRequest -Uri $Url -UseBasicParsing
    $sw.Stop()
    "Total: {0:N3}s" -f $sw.Elapsed.TotalSeconds
    "HTTP status: $($resp.StatusCode)"
}

# Validate and pretty-print an OpenAPI/Swagger spec
function openapipp {
    param([Parameter(Mandatory)][string]$SpecFile)
    npx --yes @redocly/cli lint $SpecFile
}

#########################################################################
# 12i. ENV TOOLS
#########################################################################

# Generate a .env.example from a real .env, stripping values but keeping keys
function envgen {
    param(
        [string]$Source = ".env",
        [string]$Output = ".env.example"
    )
    if (-not (Test-Path $Source)) { Write-Host "No $Source found"; return }
    Get-Content $Source |
        Where-Object { $_ -notmatch '^\s*#' -and $_.Trim() -ne "" } |
        ForEach-Object { ($_ -split '=')[0] + "=" } |
        Set-Content $Output
    Write-Host "Wrote $Output from $Source"
}

# Verify a list of required env vars are set
function envrequire {
    param([Parameter(Mandatory, ValueFromRemainingArguments)][string[]]$Vars)
    $missing = $Vars | Where-Object { -not (Get-Item "Env:$_" -ErrorAction SilentlyContinue) }
    if ($missing.Count -eq 0) {
        Write-Host "All required env vars are set"
    } else {
        Write-Host "Missing: $($missing -join ', ')"
    }
}

# Print $env: assignment statements for a .env file
function envexport {
    param([string]$File = ".env")
    if (-not (Test-Path $File)) { Write-Host "No $File found"; return }
    Get-Content $File |
        Where-Object { $_ -notmatch '^\s*#' -and $_.Trim() -ne "" } |
        ForEach-Object {
            $key, $val = $_ -split '=', 2
            "`$env:$key = '$val'"
        }
}

# Print a .env file with likely secret values masked
function envmask {
    param([string]$File = ".env")
    if (-not (Test-Path $File)) { Write-Host "No $File found"; return }
    Get-Content $File |
        Where-Object { $_ -notmatch '^\s*#' -and $_.Trim() -ne "" } |
        ForEach-Object {
            $key, $val = $_ -split '=', 2
            if ($key -match 'key|secret|token|password|pass|auth|credential') {
                $masked = if ($val -and $val.Length -gt 4) { $val.Substring(0,2) + "****" + $val.Substring($val.Length-2) } else { "****" }
                "$key=$masked"
            } else {
                "$key=$val"
            }
        }
}

# Compare .env against .env.example and report missing/extra keys
function envsync {
    param(
        [string]$EnvFile    = ".env",
        [string]$ExampleFile = ".env.example"
    )
    if (-not (Test-Path $EnvFile) -or -not (Test-Path $ExampleFile)) {
        Write-Host "Need both $EnvFile and $ExampleFile to exist"
        return
    }
    $envKeys     = Get-Content $EnvFile     | Where-Object { $_ -notmatch '^\s*#' -and $_.Trim() -ne "" } | ForEach-Object { ($_ -split '=')[0] }
    $exampleKeys = Get-Content $ExampleFile | Where-Object { $_ -notmatch '^\s*#' -and $_.Trim() -ne "" } | ForEach-Object { ($_ -split '=')[0] }
    Write-Host "--- In $ExampleFile but missing from $EnvFile ---"
    Compare-Object $exampleKeys $envKeys | Where-Object SideIndicator -eq "<=" | ForEach-Object InputObject
    Write-Host "--- In $EnvFile but not in $ExampleFile ---"
    Compare-Object $exampleKeys $envKeys | Where-Object SideIndicator -eq "=>" | ForEach-Object InputObject
}

