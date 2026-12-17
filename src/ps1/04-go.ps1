#########################################################################
# 4. GO DEVELOPMENT
#########################################################################

# Run Go tests with coverage and open the HTML coverage report in the browser
function covreport {
    go test ./... -coverprofile=$env:TEMP\cover.out
    go tool cover -html=$env:TEMP\cover.out -o $env:TEMP\cover.html
    Start-Process "$env:TEMP\cover.html"
}

# Explain why a given module is in the Go dependency graph
# Usage: gomodwhy <module-path>
function gomodwhy {
    param([Parameter(Mandatory)][string]$Module)
    Write-Host "Why is $Module in the dependency graph?"
    Write-Host "---"
    go mod why -m $Module
}

# Tidy, vet, and format a Go module in one pass
function goclean {
    gofmt -l -w .
    go vet ./...
    go mod tidy
}

# Upgrade all direct and indirect Go dependencies to their latest versions
function goupdate {
    go get -u ./...
    go mod tidy
}

# Run Go benchmarks for the current package with memory stats
# Usage: gobench [pattern]
function gobench {
    param([string]$Pattern = ".")
    go test "-bench=$Pattern" -benchmem ./...
}

# Scaffold a minimal new Go module in the current directory
# Usage: gonew <module-path>
function gonew {
    param([Parameter(Mandatory)][string]$Module)
    go mod init $Module
    @'
package main

import "fmt"

func main() {
	fmt.Println("Hello, world!")
}
'@ | Out-File -Encoding utf8 main.go
    Write-Host "Initialized Go module $Module with a starter main.go"
}

# Watch .go files and re-run tests on save (requires watchexec)
function gowatch {
    if (Get-Command watchexec -ErrorAction SilentlyContinue) {
        watchexec --exts go -- go test ./...
    } else {
        Write-Host "[!] 'watchexec' is required for gowatch on Windows."
        Write-Host "    Install: winget install watchexec.watchexec  or  scoop install watchexec"
    }
}

# Run Go tests with the race detector enabled
# Usage: gorace [./...]
function gorace {
    param([string]$Pkg = "./...")
    go test -race $Pkg
}

# Build a Go binary; output name defaults to the current directory name
# Usage: gobuild [output-name]
function gobuild {
    param([string]$Out = (Split-Path -Leaf (Get-Location).Path))
    Write-Host "Building -> $Out"
    go build -v -o $Out ./...
}

# Cross-compile a Go binary for a target OS and architecture
# Usage: goxbuild <GOOS> <GOARCH> [output]
function goxbuild {
    param(
        [Parameter(Mandatory)][string]$Goos,
        [Parameter(Mandatory)][string]$Goarch,
        [string]$Out
    )
    if (-not $Out) {
        $base = Split-Path -Leaf (Get-Location).Path
        $Out = "$base-$Goos-$Goarch"
        if ($Goos -eq "windows" -and $Out -notmatch '\.exe$') { $Out += ".exe" }
    }
    Write-Host "Building $Goos/$Goarch -> $Out"
    $env:GOOS = $Goos; $env:GOARCH = $Goarch
    go build -v -o $Out ./...
    Remove-Item Env:\GOOS -ErrorAction SilentlyContinue
    Remove-Item Env:\GOARCH -ErrorAction SilentlyContinue
}

# Run coverage in function-breakdown mode
# Usage: gocover-func
function gocover-func {
    $tmp = Join-Path $env:TEMP "cover-func.out"
    go test ./... -coverprofile=$tmp
    go tool cover -func=$tmp
}

# Show all Go environment variables
function goenv {
    go env
}

# List all packages in the current module
function golist {
    go list ./...
}

# Show the Go version and key paths
function goversion {
    go version
    Write-Host ("  GOROOT     : " + (go env GOROOT))
    Write-Host ("  GOPATH     : " + (go env GOPATH))
    Write-Host ("  GOMODCACHE : " + (go env GOMODCACHE))
    Write-Host ("  GOPROXY    : " + (go env GOPROXY))
}

# Run go test with verbose flag
# Usage: gotest [./...]
function gotest {
    param([string]$Pkg = "./...")
    go test -v $Pkg
}

# Print the module name from go.mod
function gomod-name {
    if (-not (Test-Path go.mod)) { Write-Host "No go.mod found."; return }
    (Get-Content go.mod | Where-Object { $_ -match '^module ' } | Select-Object -First 1) -replace '^module ',''
}

# Check dependencies for known vulnerabilities via govulncheck
function govscan {
    if (-not (Get-Command govulncheck -ErrorAction SilentlyContinue)) {
        Write-Host "Installing govulncheck..."
        go install golang.org/x/vuln/cmd/govulncheck@latest
    }
    govulncheck ./...
}

# Show go doc for a type
# Usage: goimpl <TypeName>
function goimpl {
    param([Parameter(Mandatory)][string]$TypeName)
    go doc $TypeName
}

