#########################################################################
# 4. GO DEVELOPMENT
#########################################################################

# Run Go tests with coverage and open the HTML coverage report in the browser
covreport() {
    go test ./... -coverprofile=/tmp/cover.out && \
    go tool cover -html=/tmp/cover.out -o /tmp/cover.html && \
    open /tmp/cover.html 2>/dev/null || xdg-open /tmp/cover.html 2>/dev/null
}

# Explain why a given module is in the Go dependency graph
# Usage: gomodwhy <module-path>
gomodwhy() {
    if [ -z "$1" ]; then
        echo "Usage: gomodwhy <module-path>"
        return 1
    fi
    echo "Why is $1 in the dependency graph?"
    echo "---"
    go mod why -m "$1"
}

# Tidy, vet, and format a Go module in one pass
goclean() {
    gofmt -l -w .
    go vet ./...
    go mod tidy
}

# Upgrade all direct and indirect Go dependencies to their latest versions
goupdate() {
    go get -u ./...
    go mod tidy
}

# Run Go benchmarks for the current package with memory stats
# Usage: gobench [pattern]
gobench() {
    go test -bench="${1:-.}" -benchmem ./...
}

# Scaffold a minimal new Go module in the current directory
# Usage: gonew <module-path>  e.g. gonew github.com/user/project
gonew() {
    if [ -z "$1" ]; then
        echo "Usage: gonew <module-path>"
        return 1
    fi
    go mod init "$1"
    cat > main.go <<'EOF'
package main

import "fmt"

func main() {
	fmt.Println("Hello, world!")
}
EOF
    echo "Initialized Go module $1 with a starter main.go"
}

# Watch .go files and re-run tests on save (requires entr)
gowatch() {
    _sharmory_need entr || return 1
    find . -name '*.go' | entr -c go test ./...
}

# Run Go tests with the race detector enabled
# Usage: gorace [./...]
gorace() {
    go test -race "${1:-./...}"
}

# Build a Go binary for the current module; output name defaults to the module base name
# Usage: gobuild [output-name]
gobuild() {
    local out="${1:-$(basename "$(go env GOMODCACHE 2>/dev/null)" 2>/dev/null)}"
    out="${1:-$(basename "$PWD")}"
    echo "Building → $out"
    go build -v -o "$out" ./...
}

# Cross-compile a Go binary for a target OS and architecture
# Usage: goxbuild <os> <arch> [output]
#   e.g. goxbuild linux amd64
#        goxbuild windows amd64 myapp.exe
goxbuild() {
    if [[ -z "$1" || -z "$2" ]]; then
        echo "Usage: goxbuild <GOOS> <GOARCH> [output]"
        echo "  Common targets: linux/amd64  darwin/arm64  windows/amd64"
        return 1
    fi
    local goos=$1 goarch=$2
    local out="${3:-$(basename "$PWD")-${goos}-${goarch}}"
    [[ "$goos" == "windows" && "$out" != *.exe ]] && out="${out}.exe"
    echo "Building ${goos}/${goarch} → $out"
    GOOS="$goos" GOARCH="$goarch" go build -v -o "$out" ./...
}

# Run coverage in function-breakdown mode (shows % per function, not just overall)
# Usage: gocover-func
gocover-func() {
    go test ./... -coverprofile=/tmp/cover-func.out 2>/dev/null
    go tool cover -func=/tmp/cover-func.out
}

# Show all Go environment variables (GOPATH, GOROOT, GOPROXY, etc.)
goenv() {
    go env
}

# List all packages in the current module
golist() {
    go list ./...
}

# Show the Go version and key paths (GOROOT, GOPATH, GOMODCACHE)
goversion() {
    go version
    printf "  GOROOT     : %s\n" "$(go env GOROOT)"
    printf "  GOPATH     : %s\n" "$(go env GOPATH)"
    printf "  GOMODCACHE : %s\n" "$(go env GOMODCACHE)"
    printf "  GOPROXY    : %s\n" "$(go env GOPROXY)"
}

# Run go test with verbose flag for the given package (default ./...)
# Usage: gotest [./...]
gotest() {
    go test -v "${1:-./...}"
}

# Print the module name from go.mod in the current directory
gomod-name() {
    if [[ ! -f go.mod ]]; then
        echo "No go.mod found in the current directory."
        return 1
    fi
    awk '/^module /{print $2; exit}' go.mod
}

# Check if any direct dependencies have known vulnerabilities (requires govulncheck)
# Usage: govscan
govscan() {
    if ! command -v govulncheck &>/dev/null; then
        echo "Installing govulncheck…"
        go install golang.org/x/vuln/cmd/govulncheck@latest || return 1
    fi
    govulncheck ./...
}

# Show all interfaces implemented by types in the current package (requires guru)
# Falls back to plain go doc when guru is not available
# Usage: goimpl <type>
goimpl() {
    if [[ -z "$1" ]]; then
        echo "Usage: goimpl <TypeName>"
        return 1
    fi
    if command -v guru &>/dev/null; then
        echo "Use guru manually: guru implements <position>"
    else
        go doc "$1"
    fi
}

