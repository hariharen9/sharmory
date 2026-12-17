#########################################################################
# 5. NODE / NPM
#########################################################################

# Delete node_modules and the appropriate lockfile, then reinstall from scratch
# Detects npm / yarn / pnpm automatically
npmclean() {
    rm -rf node_modules
    if [[ -f pnpm-lock.yaml ]]; then
        echo "pnpm project detected — removing pnpm-lock.yaml"
        rm -f pnpm-lock.yaml
        pnpm install
    elif [[ -f yarn.lock ]]; then
        echo "yarn project detected — removing yarn.lock"
        rm -f yarn.lock
        yarn install
    else
        rm -f package-lock.json
        npm install
    fi
}

# List the scripts defined in package.json
npmscripts() {
    _sharmory_need jq || return 1
    jq -r '.scripts | to_entries[] | "\(.key): \(.value)"' package.json
}

# Show outdated dependencies in a compact form
npmoutdated() {
    npm outdated
}

# Print the size of node_modules
npmsize() {
    du -sh node_modules 2>/dev/null
}

# Print the current Node.js and npm/yarn/pnpm versions
nodeversion() {
    printf "node  : %s\n" "$(node --version 2>/dev/null || echo 'not found')"
    printf "npm   : %s\n" "$(npm --version  2>/dev/null || echo 'not found')"
    command -v yarn  &>/dev/null && printf "yarn  : %s\n" "$(yarn --version)"
    command -v pnpm  &>/dev/null && printf "pnpm  : %s\n" "$(pnpm --version)"
}

# Switch to a Node.js version via nvm (if installed)
# Usage: nvmuse <version>  e.g. nvmuse 20  or nvmuse lts/iron
nvmuse() {
    if [[ -z "$1" ]]; then
        echo "Usage: nvmuse <version>  e.g. nvmuse 20  or nvmuse lts/iron"
        return 1
    fi
    if command -v nvm &>/dev/null 2>&1 || [[ -s "$NVM_DIR/nvm.sh" ]]; then
        # source nvm if it hasn't been loaded into the current shell yet
        [[ -s "$NVM_DIR/nvm.sh" ]] && source "$NVM_DIR/nvm.sh"
        nvm use "$1"
    elif command -v fnm &>/dev/null; then
        fnm use "$1"
    else
        echo "Neither nvm nor fnm found. Install one to manage Node versions."
        return 1
    fi
}

# Run TypeScript type-check without emitting files (requires tsc in PATH or node_modules)
# Usage: tscheck
tscheck() {
    local tsc_bin
    if command -v tsc &>/dev/null; then
        tsc_bin="tsc"
    elif [[ -x node_modules/.bin/tsc ]]; then
        tsc_bin="node_modules/.bin/tsc"
    else
        echo "TypeScript compiler (tsc) not found. Run: npm install typescript"
        return 1
    fi
    "$tsc_bin" --noEmit
}

# Run a package with npx, prompting to install if not cached
# Usage: npxrun <package> [args...]
npxrun() {
    if [[ -z "$1" ]]; then
        echo "Usage: npxrun <package> [args...]"
        return 1
    fi
    npx "$@"
}

# List globally installed npm packages (top-level only)
npmglobal() {
    npm list -g --depth=0
}

# Link the current package globally, then link it into another project
# Usage: npmlink [target-project-dir]
npmlink() {
    if [[ -z "$1" ]]; then
        npm link
        echo "Linked $(jq -r .name package.json 2>/dev/null || basename "$PWD") globally."
    else
        npm link "$(jq -r .name package.json 2>/dev/null || basename "$PWD")" --prefix "$1"
        echo "Linked into $1"
    fi
}

# Open an interactive Node.js REPL with the project's node_modules on the path
noderepl() {
    NODE_PATH="$(pwd)/node_modules" node
}

# Run npm audit and show a short summary
npmaudit() {
    npm audit 2>/dev/null || true
}

# Print key info about the current Node project (name, version, scripts count, deps count)
nodeinfo() {
    if [[ ! -f package.json ]]; then
        echo "No package.json in the current directory."
        return 1
    fi
    local name version scripts_count deps_count devdeps_count
    name=$(node -e "const p=require('./package.json');console.log(p.name||'(none)')" 2>/dev/null)
    version=$(node -e "const p=require('./package.json');console.log(p.version||'(none)')" 2>/dev/null)
    scripts_count=$(node -e "const p=require('./package.json');console.log(Object.keys(p.scripts||{}).length)" 2>/dev/null)
    deps_count=$(node -e "const p=require('./package.json');console.log(Object.keys(p.dependencies||{}).length)" 2>/dev/null)
    devdeps_count=$(node -e "const p=require('./package.json');console.log(Object.keys(p.devDependencies||{}).length)" 2>/dev/null)
    printf "  Name         : %s\n" "$name"
    printf "  Version      : %s\n" "$version"
    printf "  Scripts      : %s\n" "$scripts_count"
    printf "  Dependencies : %s prod, %s dev\n" "$deps_count" "$devdeps_count"
}

# Deduplicate and flatten the npm dependency tree
npmdedup() {
    npm dedupe
}

# Watch source files and re-run a npm script on change (requires nodemon or entr)
# Usage: npmwatch [script]   defaults to "dev"
npmwatch() {
    local script="${1:-dev}"
    if command -v nodemon &>/dev/null; then
        nodemon --exec "npm run $script"
    elif command -v entr &>/dev/null; then
        find . -name '*.js' -o -name '*.ts' -o -name '*.jsx' -o -name '*.tsx' \
            | grep -v node_modules \
            | entr -c npm run "$script"
    else
        echo "Install nodemon or entr to use npmwatch."
        return 1
    fi
}

