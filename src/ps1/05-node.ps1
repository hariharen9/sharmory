#########################################################################
# 5. NODE / NPM
#########################################################################

# Delete node_modules and the appropriate lockfile, then reinstall from scratch
# Detects npm / yarn / pnpm automatically
function npmclean {
    Remove-Item -Recurse -Force node_modules -ErrorAction SilentlyContinue
    if (Test-Path pnpm-lock.yaml) {
        Write-Host "pnpm project detected - removing pnpm-lock.yaml"
        Remove-Item -Force pnpm-lock.yaml -ErrorAction SilentlyContinue
        pnpm install
    } elseif (Test-Path yarn.lock) {
        Write-Host "yarn project detected - removing yarn.lock"
        Remove-Item -Force yarn.lock -ErrorAction SilentlyContinue
        yarn install
    } else {
        Remove-Item -Force package-lock.json -ErrorAction SilentlyContinue
        npm install
    }
}

# List the scripts defined in package.json
function npmscripts {
    if (-not (Test-Path package.json)) { Write-Host "No package.json here."; return }
    $pkg = Get-Content package.json -Raw | ConvertFrom-Json
    $pkg.scripts.PSObject.Properties | ForEach-Object { "$($_.Name): $($_.Value)" }
}

# Show outdated dependencies
function npmoutdated {
    npm outdated
}

# Print the size of node_modules
function npmsize {
    $size = (Get-ChildItem node_modules -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
    "{0:N2} MB" -f ($size / 1MB)
}

# Print the current Node.js and npm/yarn/pnpm versions
function nodeversion {
    $nv  = if (Get-Command node  -EA SilentlyContinue) { node  --version } else { "not found" }
    $npv = if (Get-Command npm   -EA SilentlyContinue) { npm   --version } else { "not found" }
    Write-Host "node  : $nv"
    Write-Host "npm   : $npv"
    if (Get-Command yarn -EA SilentlyContinue) { Write-Host "yarn  : $(yarn --version)" }
    if (Get-Command pnpm -EA SilentlyContinue) { Write-Host "pnpm  : $(pnpm --version)" }
}

# Switch to a Node.js version via nvm for Windows / fnm
# Usage: nvmuse <version>
function nvmuse {
    param([Parameter(Mandatory)][string]$Version)
    if (Get-Command nvm -EA SilentlyContinue) {
        nvm use $Version
    } elseif (Get-Command fnm -EA SilentlyContinue) {
        fnm use $Version
    } else {
        Write-Host "[!] Neither nvm (nvm-windows) nor fnm found."
        Write-Host "    Install fnm: winget install Schniz.fnm"
    }
}

# Run TypeScript type-check without emitting files
# Usage: tscheck
function tscheck {
    $tsc = $null
    if (Get-Command tsc -EA SilentlyContinue) { $tsc = "tsc" }
    elseif (Test-Path "node_modules\.bin\tsc.cmd") { $tsc = "node_modules\.bin\tsc.cmd" }
    elseif (Test-Path "node_modules\.bin\tsc") { $tsc = "node_modules\.bin\tsc" }
    if (-not $tsc) { Write-Host "tsc not found. Run: npm install typescript"; return }
    & $tsc --noEmit
}

# Run a package with npx
# Usage: npxrun <package> [args...]
function npxrun {
    param([Parameter(Mandatory)][string]$Package)
    npx $Package @args
}

# List globally installed npm packages (top-level only)
function npmglobal {
    npm list -g --depth=0
}

# Link the current package globally or into a target project
# Usage: npmlink [target-dir]
function npmlink {
    param([string]$Target)
    if (-not $Target) {
        npm link
        $name = if (Test-Path package.json) { (Get-Content package.json -Raw | ConvertFrom-Json).name } else { Split-Path -Leaf (Get-Location).Path }
        Write-Host "Linked $name globally."
    } else {
        $name = if (Test-Path package.json) { (Get-Content package.json -Raw | ConvertFrom-Json).name } else { Split-Path -Leaf (Get-Location).Path }
        npm link $name --prefix $Target
        Write-Host "Linked into $Target"
    }
}

# Open an interactive Node.js REPL with the project's node_modules on the path
function noderepl {
    $env:NODE_PATH = (Get-Location).Path + "\node_modules"
    node
    Remove-Item Env:\NODE_PATH -ErrorAction SilentlyContinue
}

# Run npm audit
function npmaudit {
    npm audit
}

# Print key info about the current Node project
function nodeinfo {
    if (-not (Test-Path package.json)) { Write-Host "No package.json here."; return }
    $p = Get-Content package.json -Raw | ConvertFrom-Json
    $scripts  = ($p.scripts.PSObject.Properties | Measure-Object).Count
    $deps     = if ($p.dependencies)    { ($p.dependencies.PSObject.Properties    | Measure-Object).Count } else { 0 }
    $devdeps  = if ($p.devDependencies) { ($p.devDependencies.PSObject.Properties | Measure-Object).Count } else { 0 }
    $pkgName  = if ($p.name)    { $p.name }    else { '(none)' }
    $pkgVer   = if ($p.version) { $p.version } else { '(none)' }
    Write-Host "  Name         : $pkgName"
    Write-Host "  Version      : $pkgVer"
    Write-Host "  Scripts      : $scripts"
    Write-Host "  Dependencies : $deps prod, $devdeps dev"
}

# Deduplicate the npm dependency tree
function npmdedup {
    npm dedupe
}

# Watch source files and re-run an npm script on change (requires nodemon or watchexec)
# Usage: npmwatch [script]   defaults to "dev"
function npmwatch {
    param([string]$Script = "dev")
    if (Get-Command nodemon -EA SilentlyContinue) {
        nodemon --exec "npm run $Script"
    } elseif (Get-Command watchexec -EA SilentlyContinue) {
        watchexec --exts js,ts,jsx,tsx -- npm run $Script
    } else {
        Write-Host "[!] Install nodemon or watchexec to use npmwatch."
        Write-Host "    winget install Schniz.fnm  or  scoop install watchexec"
    }
}

