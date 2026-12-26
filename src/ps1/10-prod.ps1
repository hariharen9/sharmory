#########################################################################
# 10. PRODUCTIVITY & MISC
#########################################################################

# Append a timestamped note to today's markdown notes file (~/notes/YYYY-MM-DD.md)
# Subcommands: today, list, search <text>
# Usage: note <text>   |  note today  |  note list  |  note search <text>
function note {
    param([string]$Subcommand, [Parameter(ValueFromRemainingArguments)][string[]]$Rest)
    $dir = Join-Path $HOME "notes"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $today = Get-Date -Format 'yyyy-MM-dd'
    switch ($Subcommand) {
        "list" {
            Get-ChildItem "$dir\*.md" -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending |
                Select-Object -ExpandProperty Name
        }
        "today" {
            $file = Join-Path $dir "$today.md"
            if (Test-Path $file) { Get-Content $file }
            else { Write-Host "No notes for today yet." }
        }
        "search" {
            $query = $Rest -join " "
            if (-not $query) { Write-Host "Usage: note search <text>"; return }
            Get-ChildItem "$dir\*.md" -ErrorAction SilentlyContinue |
                Select-String -Pattern $query -ErrorAction SilentlyContinue |
                ForEach-Object { "$($_.Filename):$($_.LineNumber): $($_.Line)" }
        }
        "" {
            Write-Host "Usage: note <text>          -- append a note"
            Write-Host "       note today           -- show today's notes"
            Write-Host "       note list            -- list all note files"
            Write-Host "       note search <text>   -- search across all notes"
        }
        default {
            $text = (@($Subcommand) + $Rest) -join " "
            $file = Join-Path $dir "$today.md"
            "- $(Get-Date -Format 'HH:mm') $text" | Out-File -Append -Encoding utf8 $file
            Write-Host "Saved to $file"
        }
    }
}

# Pretty-print a JSON file
# Usage: jsonpp <file>
function jsonpp {
    param([Parameter(Mandatory)][string]$Path)
    Get-Content $Path -Raw | ConvertFrom-Json | ConvertTo-Json -Depth 20
}

# Load variables from a .env-style file into environment variables
# Usage: envload [file]  (defaults to .env)
function envload {
    param([string]$Path = ".env")
    if (-not (Test-Path $Path)) {
        Write-Host "No such file: $Path"
        return
    }
    $count = 0
    Get-Content $Path | ForEach-Object {
        if ($_ -match '^\s*([A-Za-z_][A-Za-z0-9_]*)=(.*)$') {
            [System.Environment]::SetEnvironmentVariable($matches[1], $matches[2])
            $count++
        }
    }
    Write-Host "Loaded $count vars from $Path"
}

# Find files by name (fuzzy substring match) or search file contents for text
# Usage:
#   ffind -f <filename>   # find files by name
#   ffind <text>          # search file contents for text
function ffind {
    param([string]$FindFlag, [Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest)
    if ($FindFlag -eq "-f") {
        $pattern = ($Rest -join " ")
        if (-not $pattern) { Write-Host 'Usage: ffind -f <filename>'; return }
        Get-ChildItem -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -like "*$pattern*" } |
            Select-Object -ExpandProperty FullName
    } else {
        $pattern = (@($FindFlag) + $Rest) -join " "
        if (-not $pattern.Trim()) {
            Write-Host 'Usage:'
            Write-Host '  ffind -f <filename>   # Find files'
            Write-Host '  ffind <text>          # Find text in files'
            return
        }
        Get-ChildItem -Recurse -File -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -notmatch '\\(\.git|node_modules|venv|\.venv|__pycache__|dist|build)\\' } |
            Select-String -Pattern $pattern -ErrorAction SilentlyContinue
    }
}

# Look up a command's usage examples via tldr (falls back to Get-Help)
# Usage: cheat <command>
function cheat {
    param([Parameter(Mandatory)][string]$Command)
    if (Get-Command tldr -ErrorAction SilentlyContinue) {
        tldr $Command
    } else {
        Get-Help $Command
    }
}

# Quick command-line calculator
# Usage: calc "2 + 2 * 3"
function calc {
    param([Parameter(Mandatory)][string]$Expression)
    try {
        $result = [double]([System.Data.DataTable]::new().Compute($Expression, $null))
        Write-Output $result
    } catch {
        Write-Host "Invalid expression: $Expression"
        return
    }
}

# Generate a QR code for text/URL and display it in the terminal
# Usage: qr <text>
function qr {
    param([Parameter(Mandatory)][string]$Text)
    (Invoke-WebRequest "https://qrenco.de/$Text" -UseBasicParsing).Content
}

# Append a timestamped entry to ~/todo.md; list or mark entries done
# Usage: todo [text]   |   todo done <pattern>
function todo {
    param([string]$Subcommand, [Parameter(ValueFromRemainingArguments)][string[]]$Rest)
    $file = Join-Path $HOME "todo.md"
    switch ($Subcommand) {
        "done" {
            $pattern = $Rest -join " "
            if (-not $pattern) { Write-Host "Usage: todo done <pattern>"; return }
            if (-not (Test-Path $file)) { Write-Host "No todo file yet."; return }
            $lines   = Get-Content $file
            $matched = $false
            $out     = foreach ($line in $lines) {
                if (-not $matched -and $line -match '^\- \[ \].*' + [regex]::Escape($pattern)) {
                    $matched = $true
                    $line -replace '^\- \[ \]', '- [x]'
                } else {
                    $line
                }
            }
            $out | Set-Content -Encoding UTF8 $file
            if ($matched) { Write-Host "Marked done: $pattern" }
            else { Write-Host "No open todo matched: $pattern" }
        }
        "" {
            if (Test-Path $file) { Get-Content $file }
            else { Write-Host 'No todo file yet. Run: todo <text>' }
        }
        default {
            $text = (@($Subcommand) + $Rest) -join " "
            if (-not (Test-Path $file)) { "# Todos`n" | Out-File -Encoding utf8 $file }
            ("- [ ] {0} {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm"), $text) | Out-File -Append -Encoding utf8 $file
            Write-Host "Added: $text"
        }
    }
}

# Scaffold a project directory with README, .gitignore, and .env.example
# Usage: mkproject <name> [go|node|python]
function mkproject {
    param(
        [Parameter(Mandatory)][string]$Name,
        [string]$Template = "bare"
    )
    if (Test-Path $Name) {
        Write-Host "Directory '$Name' already exists."
        return
    }
    New-Item -ItemType Directory -Force -Path $Name | Out-Null
    Set-Location $Name
    @"
# $Name

> Add project description here.

## Getting Started

## License

MIT
"@ | Out-File -Encoding utf8 README.md
    @"
# Copy this file to .env and fill in your values

APP_ENV=development
LOG_LEVEL=info
"@ | Out-File -Encoding utf8 .env.example

    switch ($Template) {
        "go" {
            "*.out`n*.test`nvendor/`n*.log`n.env`n" | Out-File -Encoding utf8 .gitignore
            go mod init $Name 2>$null
            @'
package main

import "fmt"

func main() {
	fmt.Println("Hello!")
}
'@ | Out-File -Encoding utf8 main.go
        }
        "node" {
            "node_modules/`ndist/`n.env`n*.log`n" | Out-File -Encoding utf8 .gitignore
            (@{ name = $Name; version = "0.1.0"; description = ""; main = "index.js"; scripts = @{ start = "node index.js" } } | ConvertTo-Json) | Out-File -Encoding utf8 package.json
            "console.log('Hello from $Name!');" | Out-File -Encoding utf8 index.js
        }
        "python" {
            "venv/`n__pycache__/`n*.pyc`n.env`n*.egg-info/`ndist/`nbuild/`n" | Out-File -Encoding utf8 .gitignore
            "# $Name`n`nrequirements:`n" | Out-File -Encoding utf8 requirements.txt
            @'
def main():
    print("Hello!")

if __name__ == "__main__":
    main()
'@ | Out-File -Encoding utf8 main.py
        }
        default {
            ".env`n*.log`n" | Out-File -Encoding utf8 .gitignore
        }
    }

    git init -q
    git add -A
    git commit -q -m "Initial commit ($Template)"
    Write-Host "Project '$Name' created with template '$Template'"
    Write-Host "   $(Get-Location)"
}

# Convert between Unix epoch and human-readable datetime
# Usage: epoch | epoch <epoch> | epoch <date>
function epoch {
    param([string]$Value)
    if (-not $Value) {
        $now = [DateTimeOffset]::Now
        Write-Host ("Epoch   : {0}" -f $now.ToUnixTimeSeconds())
        Write-Host ("Human   : {0}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss zzz"))
        return
    }
    if ($Value -match '^[0-9]+$') {
        [DateTimeOffset]::FromUnixTimeSeconds([int64]$Value).LocalDateTime.ToString("yyyy-MM-dd HH:mm:ss zzz")
    } else {
        ([DateTimeOffset]::Parse($Value)).ToUnixTimeSeconds()
    }
}

# Diff two JSON files after normalizing
# Usage: diffjson <file-a> <file-b>
function diffjson {
    param(
        [Parameter(Mandatory)][string]$FileA,
        [Parameter(Mandatory)][string]$FileB
    )
    if (-not (Test-Path $FileA)) { Write-Host "Not found: $FileA"; return }
    if (-not (Test-Path $FileB)) { Write-Host "Not found: $FileB"; return }
    $ja = (Get-Content $FileA -Raw | ConvertFrom-Json | ConvertTo-Json -Depth 20)
    $jb = (Get-Content $FileB -Raw | ConvertFrom-Json | ConvertTo-Json -Depth 20)
    if ($ja -eq $jb) { return }
    Compare-Object ($ja -split "`n") ($jb -split "`n") | ForEach-Object {
        if ($_.SideIndicator -eq "<=") { Write-Host ("- {0}" -f $_.InputObject) }
        else { Write-Host ("+ {0}" -f $_.InputObject) }
    }
}

# Retry a command with exponential backoff
# Usage: retry <max-attempts> <command> [args...]
function retry {
    param(
        [Parameter(Mandatory, Position = 0)][int]$MaxAttempts,
        [Parameter(Mandatory, Position = 1)][string]$CommandName,
        [Parameter(ValueFromRemainingArguments = $true)][string[]]$RetryArgs
    )
    $attempt = 1
    $wait = 1
    while ($true) {
        $ok = $true
        try {
            if ($RetryArgs) { & $CommandName @RetryArgs } else { & $CommandName }
            if (-not $?) { $ok = $false }
        } catch {
            $ok = $false
        }
        if ($ok) {
            if ($attempt -gt 1) { Write-Host "Succeeded on attempt $attempt." }
            return
        }
        if ($attempt -ge $MaxAttempts) {
            Write-Host ("Command failed after {0} attempt(s): {1}" -f $MaxAttempts, $CommandName)
            return
        }
        Write-Host ("Attempt {0}/{1} failed. Retrying in {2}s..." -f $attempt, $MaxAttempts, $wait)
        Start-Sleep -Seconds $wait
        $wait = $wait * 2
        $attempt++
    }
}

# Fuzzy-search command history and paste the selection into the readline buffer
# Usage: hist
function hist {
    if (-not (Test-SharmoryDependency fzf)) { return }
    $selected = Get-History | ForEach-Object { $_.CommandLine } |
        fzf --tac --no-sort --prompt="history> "
    if ($selected) {
        [Microsoft.PowerShell.PSConsoleReadLine]::Insert($selected)
    }
}

# Apply a user-defined project template from $HOME\.sharmory\templates\<name>\
# Copies all files from the template into a new directory named <project>
# Usage: mktemplate <template-name> <project-name>
function mktemplate {
    param([string]$TemplateName, [string]$ProjectName)
    $tbase = Join-Path $HOME ".sharmory\templates"
    if (-not $TemplateName -or -not $ProjectName) {
        Write-Host "Usage: mktemplate <template-name> <project-name>"
        if (Test-Path $tbase) {
            Write-Host "Available templates:"
            Get-ChildItem $tbase -Directory -ErrorAction SilentlyContinue |
                ForEach-Object { Write-Host "  $($_.Name)" }
        } else {
            Write-Host "No templates found. Create one at $tbase\<name>\"
        }
        return
    }
    $tdir = Join-Path $tbase $TemplateName
    if (-not (Test-Path $tdir)) { Write-Host "Template not found: $tdir"; return }
    if (Test-Path $ProjectName) { Write-Host "Directory '$ProjectName' already exists."; return }
    Copy-Item $tdir $ProjectName -Recurse
    Set-Location $ProjectName
    Write-Host "Project '$ProjectName' created from template '$TemplateName'"
    Write-Host "  $((Get-Location).Path)"
}

# Load a named env profile from $HOME\.sharmory\envprofiles\<name>.env
# Usage: envswitch <profile-name>   (omit to list available profiles)
function envswitch {
    param([string]$ProfileName)
    $pdir = Join-Path $HOME ".sharmory\envprofiles"
    if (-not $ProfileName) {
        Write-Host "Available env profiles:"
        if (Test-Path $pdir) {
            Get-ChildItem "$pdir\*.env" -ErrorAction SilentlyContinue |
                ForEach-Object { Write-Host "  $($_.BaseName)" }
        } else {
            Write-Host "  (none — create files in $pdir\)"
        }
        return
    }
    $profile = Join-Path $pdir "$ProfileName.env"
    if (-not (Test-Path $profile)) { Write-Host "Profile not found: $profile"; return }
    $count = 0
    Get-Content $profile | ForEach-Object {
        if ($_ -match '^\s*([A-Za-z_][A-Za-z0-9_]*)=(.*)$') {
            [System.Environment]::SetEnvironmentVariable($matches[1], $matches[2], "Process")
            $count++
        }
    }
    Write-Host "Loaded env profile '$ProfileName' ($count vars) from $profile"
}

# Run a quick internet speed test via speedtest-cli, fast-cli, or curl fallback
# Usage: speed
function speed {
    if (Get-Command speedtest-cli -EA SilentlyContinue) {
        speedtest-cli --simple
    } elseif (Get-Command speedtest -EA SilentlyContinue) {
        speedtest
    } elseif (Get-Command fast -EA SilentlyContinue) {
        fast
    } else {
        Write-Host "No speed test tool found."
        Write-Host "Install one of:"
        Write-Host "  pip install speedtest-cli   -> speedtest-cli"
        Write-Host "  npm install -g fast-cli     -> fast"
        Write-Host ""
        Write-Host "Falling back to a rough curl download benchmark..."
        $url = "https://speed.cloudflare.com/__down?bytes=10000000"
        $tmp = [System.IO.Path]::GetTempFileName()
        $sw  = [System.Diagnostics.Stopwatch]::StartNew()
        Invoke-WebRequest $url -OutFile $tmp -UseBasicParsing | Out-Null
        $sw.Stop()
        Remove-Item $tmp -ErrorAction SilentlyContinue
        $ms   = $sw.Elapsed.TotalMilliseconds
        $mbps = [math]::Round((10 * 8 * 1000) / $ms, 1)
        Write-Host ("Download ~10 MB in {0:N0} ms -> ~{1} Mbps (rough estimate)" -f $ms, $mbps)
    }
}

# Copy your SSH public key to a remote host's authorized_keys
# Usage: sshcopy <user@host> [identity-file]
function sshcopy {
    param(
        [Parameter(Mandatory)][string]$Target,
        [string]$IdentityFile
    )
    if (Get-Command ssh-copy-id -EA SilentlyContinue) {
        if ($IdentityFile) { ssh-copy-id -i $IdentityFile $Target }
        else               { ssh-copy-id $Target }
        return
    }
    $pubkey = if ($IdentityFile) {
        $f = $IdentityFile -replace '\.pub$', ''
        if (Test-Path "$f.pub") { Get-Content "$f.pub" -Raw }
        elseif (Test-Path $IdentityFile) { Get-Content $IdentityFile -Raw }
    } else {
        $k = Get-ChildItem "$HOME\.ssh\*.pub" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($k) { Get-Content $k.FullName -Raw }
    }
    if (-not $pubkey) {
        Write-Host "No public key found. Generate one with: genssh <name>"
        return
    }
    $pubkey = $pubkey.Trim()
    Write-Host "Copying key to $Target..."
    $cmd = "mkdir -p ~/.ssh && chmod 700 ~/.ssh && echo '$pubkey' >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
    ssh $Target $cmd
    Write-Host "Key copied. Try: ssh $Target"
}

# List user-defined aliases in a clean, aligned table
# Usage: alias-list [pattern]
function alias-list {
    param([string]$Pattern)
    $aliases = Get-Alias | Where-Object { $_.Options -notmatch 'ReadOnly|AllScope' } |
        Sort-Object Name
    if ($Pattern) {
        $aliases = $aliases | Where-Object { $_.Name -match $Pattern -or $_.Definition -match $Pattern }
    }
    if (-not $aliases) { Write-Host "No user-defined aliases found."; return }
    $maxLen = ($aliases | ForEach-Object { $_.Name.Length } | Measure-Object -Maximum).Maximum
    "{0,-$maxLen}  {1}" -f "ALIAS", "COMMAND"
    "{0,-$maxLen}  {1}" -f ("-" * $maxLen), "-------"
    $aliases | ForEach-Object {
        "{0,-$maxLen}  {1}" -f $_.Name, $_.Definition
    }
}


# Pretty-print a CSV file as an aligned terminal table
# Usage: csvview <file.csv>
function csvview {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path $Path)) {
        Write-Host "File not found: $Path"
        return
    }
    Import-Csv $Path | Format-Table -AutoSize
}

# Convert a JSON file to YAML
# Usage: json2yaml <file.json>
function json2yaml {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path $Path)) {
        Write-Host "File not found: $Path"
        return
    }
    if (Get-Command yq -ErrorAction SilentlyContinue) {
        yq -P $Path
        return
    }
    $py = if (Get-Command python -ErrorAction SilentlyContinue) { "python" }
          elseif (Get-Command python3 -ErrorAction SilentlyContinue) { "python3" }
          else { $null }
    if (-not $py) {
        Write-Host "[!] Requires 'yq' or Python." -ForegroundColor Yellow
        return
    }
    & $py -c "
import json, sys
data = json.load(open(sys.argv[1], encoding='utf-8'))
try:
    import yaml
    print(yaml.safe_dump(data, sort_keys=False, default_flow_style=False), end='')
except ImportError:
    def emit(obj, indent=0):
        pad = '  ' * indent
        if isinstance(obj, dict):
            for k, v in obj.items():
                if isinstance(v, (dict, list)) and v:
                    print(f'{pad}{k}:')
                    emit(v, indent + 1)
                else:
                    print(f'{pad}{k}: {json.dumps(v)}')
        elif isinstance(obj, list):
            for item in obj:
                if isinstance(item, (dict, list)):
                    print(f'{pad}-')
                    emit(item, indent + 1)
                else:
                    print(f'{pad}- {json.dumps(item)}')
        else:
            print(f'{pad}{json.dumps(obj)}')
    emit(data)
" $Path
}

# Convert a YAML file to JSON
# Usage: yaml2json <file.yaml>
function yaml2json {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path $Path)) {
        Write-Host "File not found: $Path"
        return
    }
    if (Get-Command yq -ErrorAction SilentlyContinue) {
        yq -o=json $Path
        return
    }
    $py = if (Get-Command python -ErrorAction SilentlyContinue) { "python" }
          elseif (Get-Command python3 -ErrorAction SilentlyContinue) { "python3" }
          else { $null }
    if (-not $py) {
        Write-Host "[!] Requires 'yq' or Python with PyYAML." -ForegroundColor Yellow
        return
    }
    & $py -c "
import json, sys
try:
    import yaml
except ImportError:
    print('Requires yq or PyYAML (pip install pyyaml).', file=sys.stderr)
    sys.exit(1)
with open(sys.argv[1], encoding='utf-8') as f:
    print(json.dumps(yaml.safe_load(f), indent=2))
" $Path
}
