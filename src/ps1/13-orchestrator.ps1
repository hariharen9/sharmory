#########################################################################
# 13. ORCHESTRATOR — HUD, catalog, doctor
#########################################################################

{{SHARMORY_REGISTRY}}

function Get-SharmoryRegistryEntry {
    param([Parameter(Mandatory)][string]$Name)
    Get-SharmoryRegistry | Where-Object { $_.Name -eq $Name } | Select-Object -First 1
}

function Show-SharmoryUsage {
    @"
Usage: sharmory [list|search|help|run|doctor|setup|bench] [args]

  sharmory                    Interactive HUD (fzf, or a numbered menu)
  sharmory list [category]    List commands
  sharmory search <keyword>   Search commands by name or description
  sharmory help [name]        Explain a command (or this orchestrator)
  sharmory run <name> [args]  Run a catalogued command
  sharmory doctor             Environment health check
  sharmory setup              Install optional CLI tools (fzf, jq, eza, tldr)
  sharmory bench [n]          Source-time benchmark (default 10 runs)

Categories: files git docker k8s go node python net security system prod jenkins gitlab aws terraform ruby java db dev react cron api env ai meta
"@
}

function Show-SharmoryList {
    param([string]$Category)
    $rows = Get-SharmoryRegistry
    if ($Category) {
        $rows = $rows | Where-Object { $_.Category -eq $Category }
    }
    if (-not $rows) {
        Write-Output "No commands in category: $Category"
        return
    }
    Write-Output ("{0,-10} {1,-22} {2}" -f "CATEGORY", "NAME", "DESCRIPTION")
    Write-Output ("{0,-10} {1,-22} {2}" -f "--------", "----", "-----------")
    foreach ($r in $rows) {
        Write-Output ("{0,-10} {1,-22} {2}" -f $r.Category, $r.Name, $r.Description)
    }
}

function Show-SharmorySearch {
    param([string]$Query)
    if (-not $Query) {
        Write-Output "Usage: sharmory search <keyword>"
        return
    }
    $q = $Query.ToLower()
    $rows = Get-SharmoryRegistry | Where-Object {
        $_.Name.ToLower().Contains($q) -or
        $_.Description.ToLower().Contains($q) -or
        $_.Category.ToLower().Contains($q)
    }
    if (-not $rows) {
        Write-Output "No commands matching: $Query"
        return
    }
    Write-Output ("{0,-10} {1,-22} {2}" -f "CATEGORY", "NAME", "DESCRIPTION")
    Write-Output ("{0,-10} {1,-22} {2}" -f "--------", "----", "-----------")
    foreach ($r in $rows) {
        Write-Output ("{0,-10} {1,-22} {2}" -f $r.Category, $r.Name, $r.Description)
    }
}

function Show-SharmoryHelp {
    param([string]$Name)
    if (-not $Name -or $Name -eq "sharmory") {
        Show-SharmoryUsage
        return
    }
    $row = Get-SharmoryRegistryEntry $Name
    if (-not $row) {
        Write-Output "Unknown command: $Name"
        Write-Output "Try: sharmory list"
        return
    }
    Write-Output "$($row.Name)  ($($row.Category))"
    Write-Output "  $($row.Description)"
    Write-Output "  Usage: $($row.Usage)"
    if ($row.Deps) {
        Write-Output "  Optional: $($row.Deps)"
    }
}

function Invoke-SharmoryRun {
    param(
        [string]$Name,
        [string[]]$RunArgs
    )
    if (-not $Name) {
        Write-Output "Usage: sharmory run <name> [args...]"
        return
    }
    if ($Name -eq "sharmory") {
        Show-SharmoryUsage
        return
    }
    if ($Name -eq "sharmory-doctor" -or $Name -eq "doctor") {
        sharmory-doctor
        return
    }
    if ($Name -eq "sharmory-setup" -or $Name -eq "setup") {
        sharmory-setup
        return
    }
    if ($Name -eq "sharmory-bench" -or $Name -eq "bench") {
        sharmory-bench @RunArgs
        return
    }
    $row = Get-SharmoryRegistryEntry $Name
    if (-not $row) {
        Write-Output "Unknown command: $Name"
        return
    }
    $fn = Get-Command $Name -CommandType Function -ErrorAction SilentlyContinue
    if (-not $fn) {
        Write-Output "Not defined in this shell: $Name"
        return
    }
    if ($RunArgs -and $RunArgs.Count -gt 0) {
        & $Name @RunArgs
    } else {
        & $Name
    }
}

function Test-SharmoryNeedsArgs {
    param([string]$Usage)
    return ($Usage -like "*<*")
}

function Invoke-SharmoryPromptAndRun {
    param([string]$Name)
    if ($Name -eq "sharmory") {
        Show-SharmoryUsage
        return
    }
    if ($Name -eq "sharmory-doctor" -or $Name -eq "doctor") {
        sharmory-doctor
        return
    }
    if ($Name -eq "sharmory-setup" -or $Name -eq "setup") {
        sharmory-setup
        return
    }
    if ($Name -eq "sharmory-bench" -or $Name -eq "bench") {
        sharmory-bench
        return
    }
    $row = Get-SharmoryRegistryEntry $Name
    if (-not $row) {
        Write-Output "Unknown command: $Name"
        return
    }
    Write-Host ""
    Show-SharmoryHelp $Name
    if (Test-SharmoryNeedsArgs $row.Usage) {
        $line = Read-Host "args (empty cancels)"
        if (-not $line) {
            Write-Host "Cancelled."
            return
        }
        $split = $line -split '\s+', 0, "RegexMatch"
        Invoke-SharmoryRun $Name $split
    } else {
        Invoke-SharmoryRun $Name @()
    }
}

function Start-SharmoryHudFzf {
    $entries = Get-SharmoryRegistry
    while ($true) {
        $tsv = foreach ($r in $entries) {
            $dep = if ($r.Deps) { $r.Deps } else { "none" }
            "{0}`t{1}`t{2}`t{3}`t{4}" -f $r.Category, $r.Name, $r.Description, $r.Usage, $dep
        }
        $selection = $tsv | fzf --delimiter="`t" --with-nth=1,2,3 --prompt="sharmory> " --header="Enter to run, Esc to quit" --preview="printf 'Usage: %s\nOptional: %s\n' {4} {5}" --preview-window="down,3:wrap"
        if (-not $selection) { return }
        $name = ($selection -split "`t")[1]
        Invoke-SharmoryPromptAndRun $name
        Write-Host ""
    }
}

function Start-SharmoryHudMenu {
    $entries = @(Get-SharmoryRegistry)
    Write-Host "Sharmory HUD  (no fzf - numbered menu)"
    Write-Host "Commands: list [cat] | help <name> | <number> | <name> | doctor | setup | bench | q"
    Write-Host ""
    Write-Host ("  {0,3}  {1,-10} {2,-22} {3}" -f "#", "CATEGORY", "NAME", "DESCRIPTION")
    $i = 1
    foreach ($r in $entries) {
        Write-Host ("  {0,3}  {1,-10} {2,-22} {3}" -f $i, $r.Category, $r.Name, $r.Description)
        $i++
    }
    while ($true) {
        $line = Read-Host "sharmory"
        if ($null -eq $line) { return }
        $line = $line.Trim()
        if (-not $line) { continue }
        $parts = $line -split '\s+', 2
        $cmd = $parts[0]
        $rest = if ($parts.Count -gt 1) { $parts[1] } else { "" }
        switch -Regex ($cmd) {
            '^(q|quit|exit)$' { return }
            '^doctor$' { sharmory-doctor }
            '^setup$' { sharmory-setup }
            '^bench$' { sharmory-bench $rest }
            '^list$' { Show-SharmoryList $rest }
            '^help$' {
                if ($rest) { Show-SharmoryHelp $rest } else { Show-SharmoryUsage }
            }
            '^\d+$' {
                $idx = [int]$cmd
                if ($idx -lt 1 -or $idx -gt $entries.Count) {
                    Write-Output "No command numbered $idx"
                } else {
                    Invoke-SharmoryPromptAndRun $entries[$idx - 1].Name
                }
            }
            default { Invoke-SharmoryPromptAndRun $cmd }
        }
        Write-Host ""
    }
}

function Start-SharmoryHud {
    if (Get-Command fzf -ErrorAction SilentlyContinue) {
        Start-SharmoryHudFzf
    } else {
        Start-SharmoryHudMenu
    }
}

function Get-SharmoryInstallHint {
    param([string]$Tool)
    switch ($Tool) {
        "fzf" { "winget install fzf  |  brew install fzf  |  apt install fzf" }
        "jq" { "winget install jqlang.jq  |  brew install jq  |  apt install jq" }
        "eza" { "winget install eza-community.eza  |  brew install eza" }
        "tldr" { "winget install tldr  |  npm install -g tldr  |  brew install tldr" }
        "python" { "winget install Python.Python.3.12  |  brew install python" }
        "go" { "winget install GoLang.Go  |  brew install go" }
        "node" { "winget install OpenJS.NodeJS  |  brew install node" }
        "openssl" { "winget install ShiningLight.OpenSSL  |  brew install openssl" }
        default { "install $Tool via your package manager" }
    }
}

function Get-SharmorySetupWhy {
    param([string]$Tool)
    switch ($Tool) {
        "fzf" { "fuzzy HUD, gstash, kdesc" }
        "jq" { "jsonpp, Jenkins helpers" }
        "eza" { "richer lsd listings" }
        "tldr" { "cheat examples" }
        default { "optional Sharmory helper" }
    }
}

function Get-SharmoryWingetId {
    param([string]$Tool)
    switch ($Tool) {
        "fzf" { "junegunn.fzf" }
        "jq" { "jqlang.jq" }
        "eza" { "eza-community.eza" }
        "tldr" { "tldr" }
        default { $Tool }
    }
}

function Install-SharmoryOptionalTool {
    param([string]$Tool)
    $id = Get-SharmoryWingetId $Tool
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        Write-Host "-> winget install --id $id"
        winget install --id $id -e --accept-package-agreements --accept-source-agreements
        return
    }
    if (Get-Command scoop -ErrorAction SilentlyContinue) {
        Write-Host "-> scoop install $Tool"
        scoop install $Tool
        return
    }
    if (Get-Command choco -ErrorAction SilentlyContinue) {
        Write-Host "-> choco install $Tool -y"
        choco install $Tool -y
        return
    }
    Write-Host "No winget, scoop, or chocolatey found."
    Write-Host ("  " + (Get-SharmoryInstallHint $Tool))
}

# Install optional CLI enhancers. Never installs Docker/K8s/Go/Node/Python.
function sharmory-setup {
    $tools = @("fzf", "jq", "eza", "tldr")
    Write-Output "Sharmory setup"
    Write-Output "Optional CLI tools only. Skips Docker, Kubernetes, Go, Node, and Python."
    Write-Output ""

    $missing = @()
    foreach ($t in $tools) {
        if (Get-Command $t -ErrorAction SilentlyContinue) {
            Write-Output ("  [ok]   {0,-8} {1}" -f $t, (Get-SharmorySetupWhy $t))
        } else {
            Write-Output ("  [miss] {0,-8} {1}" -f $t, (Get-SharmorySetupWhy $t))
            $missing += $t
        }
    }

    if ($missing.Count -eq 0) {
        Write-Output ""
        Write-Output "Nothing to install."
        return
    }

    if (-not (Test-SharmoryInteractiveInput)) {
        Write-Output ""
        Write-Output "Not a TTY - no installs. Re-run sharmory-setup in a terminal, or:"
        foreach ($t in $missing) {
            Write-Output ("  " + (Get-SharmoryInstallHint $t))
        }
        return
    }

    Write-Host ""
    Write-Host "For each missing tool: [i]nstall  [s]kip  [a] skip all remaining  [q]uit"
    foreach ($t in $missing) {
        Write-Host ""
        Write-Host "$t - $(Get-SharmorySetupWhy $t)"
        Write-Host ("  hint: " + (Get-SharmoryInstallHint $t))
        $choice = Read-Host "  [i/s/a/q]"
        if ($null -eq $choice) { return }
        $choice = $choice.Trim().ToLower()
        switch -Regex ($choice) {
            '^(i|install|y|yes)$' { Install-SharmoryOptionalTool $t }
            '^(a|all)$' { Write-Host "Skipping remaining tools."; return }
            '^(q|quit)$' { Write-Host "Stopped."; return }
            default { Write-Host "Skipped $t." }
        }
    }
    Write-Host ""
    Write-Host "Done. New tools are available in new shells (or after refreshing PATH)."
}

# Time how long a clean PowerShell takes to dot-source this file (not $PROFILE).
# Usage: sharmory-bench [runs]
function sharmory-bench {
    param([int]$Runs = 10)
    if ($Runs -lt 1) {
        Write-Host "Usage: sharmory-bench [runs]"
        return
    }
    $src = $script:SharmoryFile
    if (-not $src -or -not (Test-Path $src)) {
        $src = Join-Path $HOME "sharmory\functions.ps1"
    }
    if (-not (Test-Path $src)) {
        Write-Host "Cannot find functions.ps1"
        return
    }

    $exe = (Get-Process -Id $PID).Path
    Write-Output "Sharmory bench"
    Write-Output "  file : $src"
    Write-Output "  host : $exe"
    Write-Output "  runs : $Runs  (1 warmup discarded)"
    Write-Output ""

    $esc = $src.Replace("'", "''")
    $cmd = @"
`$sw = [System.Diagnostics.Stopwatch]::StartNew()
. '$esc'
`$sw.Stop()
Write-Output `$sw.Elapsed.TotalMilliseconds
"@

    $null = & $exe -NoProfile -NonInteractive -Command $cmd 2>$null
    $times = @()
    for ($i = 1; $i -le $Runs; $i++) {
        $raw = & $exe -NoProfile -NonInteractive -Command $cmd 2>$null
        if ($null -eq $raw -or "$raw" -eq "") { continue }
        $ms = [double]$raw
        $times += $ms
        Write-Output ("  run {0,-3} {1,8:N3} ms" -f $i, $ms)
    }

    if ($times.Count -lt 1) {
        Write-Output "Could not spawn a clean PowerShell to measure."
        return
    }
    $stats = $times | Measure-Object -Minimum -Maximum -Average
    Write-Output ""
    Write-Output ("  min  {0:N3} ms" -f $stats.Minimum)
    Write-Output ("  avg  {0:N3} ms" -f $stats.Average)
    Write-Output ("  max  {0:N3} ms" -f $stats.Maximum)
    Write-Output ""
    Write-Output "  Oh-My-Zsh commonly adds 200-800 ms to every new tab."
    Write-Output "  Sharmory is one sourced file - no plugin manager."
    if ($stats.Average -lt 5) {
        Write-Output "  Badge: sub-5ms source time on this machine."
    } else {
        Write-Output ("  This host averaged {0:N1} ms (Windows PowerShell parse is heavier than Zsh)." -f $stats.Average)
        Write-Output "  The sub-5ms badge is the Zsh source target on Mac/Linux SSDs."
    }
}

function Write-SharmoryDoctorLine {
    param([string]$Status, [string]$Label, [string]$Detail)
    Write-Output ("  [{0}] {1,-12} {2}" -f $Status, $Label, $Detail)
}

function sharmory-doctor {
    $ok = 0; $warn = 0; $miss = 0
    Write-Output "Sharmory doctor"
    Write-Output ""

    $loaded = [bool](Get-Command sharmory -CommandType Function -ErrorAction SilentlyContinue)
    if ($loaded) {
        Write-SharmoryDoctorLine "ok" "Sharmory" "loaded"
        $ok++
    } else {
        Write-SharmoryDoctorLine "miss" "Sharmory" "not sourced"
        $miss++
    }

    $installPath = Join-Path $HOME "sharmory\functions.ps1"
    if (Test-Path $installPath) {
        Write-SharmoryDoctorLine "ok" "Install" $installPath
        $ok++
    } else {
        Write-SharmoryDoctorLine "warn" "Install" "canonical path not found ($installPath)"
        $warn++
    }

    # Check that $PROFILE sources sharmory
    if (Test-Path $PROFILE) {
        $profileContent = Get-Content $PROFILE -Raw -ErrorAction SilentlyContinue
        if ($profileContent -match 'sharmory') {
            Write-SharmoryDoctorLine "ok" "PROFILE" "source line present"
            $ok++
        } else {
            Write-SharmoryDoctorLine "warn" "PROFILE" "no sharmory source line found in `$PROFILE"
            $warn++
        }
    } else {
        Write-SharmoryDoctorLine "warn" "PROFILE" "`$PROFILE not found ($PROFILE)"
        $warn++
    }

    Write-SharmoryDoctorLine "ok" "Shell" ("PowerShell {0}" -f $PSVersionTable.PSVersion)
    $ok++

    if (Get-Command git -ErrorAction SilentlyContinue) {
        $gver = (git --version 2>$null)
        $gname = (git config user.name 2>$null)
        $gmail = (git config user.email 2>$null)
        if ($gname -and $gmail) {
            Write-SharmoryDoctorLine "ok" "Git" "$gver ($gname <$gmail>)"
            $ok++
        } else {
            Write-SharmoryDoctorLine "warn" "Git" "$gver (user.name/email not set)"
            $warn++
        }
    } else {
        Write-SharmoryDoctorLine "miss" "Git" "not installed"
        $miss++
    }

    $pubs = @(Get-ChildItem "$HOME\.ssh\*.pub" -ErrorAction SilentlyContinue)
    if ($pubs.Count -gt 0) {
        Write-SharmoryDoctorLine "ok" "SSH" "$($pubs.Count) public key(s) in ~/.ssh"
        $ok++
    } else {
        Write-SharmoryDoctorLine "warn" "SSH" "no ~/.ssh/*.pub keys found"
        $warn++
    }

    if (Get-Command docker -ErrorAction SilentlyContinue) {
        $dockerCmd = Get-Command docker
        $daemonOk = $false
        if ($dockerCmd.CommandType -eq "Function") {
            $daemonOk = $true
        } else {
            docker info 2>$null | Out-Null
            if ($LASTEXITCODE -eq 0) { $daemonOk = $true }
        }
        if ($daemonOk) {
            Write-SharmoryDoctorLine "ok" "Docker" "daemon reachable"
            $ok++
        } else {
            Write-SharmoryDoctorLine "warn" "Docker" "installed, daemon not reachable"
            $warn++
        }
    } else {
        Write-SharmoryDoctorLine "miss" "Docker" "not installed"
        $miss++
    }

    if (Get-Command kubectl -ErrorAction SilentlyContinue) {
        Write-SharmoryDoctorLine "ok" "kubectl" "installed"
        $ok++
    } else {
        Write-SharmoryDoctorLine "miss" "kubectl" "not installed"
        $miss++
    }

    Write-Output ""
    Write-Output "Optional tools"
    foreach ($tool in @("fzf", "jq", "eza", "tldr", "go", "node", "openssl", "watchexec")) {
        if (Get-Command $tool -ErrorAction SilentlyContinue) {
            Write-SharmoryDoctorLine "ok" $tool "installed"
            $ok++
        } else {
            Write-SharmoryDoctorLine "miss" $tool (Get-SharmoryInstallHint $tool)
            $miss++
        }
    }

    # Python: check presence and minimum version (3.8+)
    $pyCmd = if (Get-Command python -ErrorAction SilentlyContinue) { "python" }
             elseif (Get-Command python3 -ErrorAction SilentlyContinue) { "python3" }
             else { $null }
    if ($pyCmd) {
        $pyver = & $pyCmd -c "import sys; print('%d.%d' % sys.version_info[:2])" 2>$null
        if ($pyver -match '^(\d+)\.(\d+)$') {
            $maj = [int]$Matches[1]; $min = [int]$Matches[2]
            if ($maj -ge 3 -and $min -ge 8) {
                Write-SharmoryDoctorLine "ok" "python" "v$pyver (>= 3.8)"
                $ok++
            } else {
                Write-SharmoryDoctorLine "warn" "python" "v$pyver installed but < 3.8 required"
                $warn++
            }
        } else {
            Write-SharmoryDoctorLine "ok" "python" "installed (version unknown)"
            $ok++
        }
    } else {
        Write-SharmoryDoctorLine "miss" "python" (Get-SharmoryInstallHint "python")
        $miss++
    }

    # Version comparison: local vs latest GitHub release
    Write-Output ""
    Write-Output "Version"
    $localVer = $script:SharmoryVersion
    Write-SharmoryDoctorLine "ok" "Local" "v$localVer"
    $ok++
    try {
        $rel = Invoke-RestMethod "https://api.github.com/repos/hariharen9/sharmory/releases/latest" -ErrorAction Stop
        $latest = $rel.tag_name -replace '^v', ''
        if ($latest -eq $localVer) {
            Write-SharmoryDoctorLine "ok" "Remote" "v$latest -- up to date"
            $ok++
        } else {
            Write-SharmoryDoctorLine "warn" "Remote" "v$latest available (you have v$localVer) -- run sharmory-update"
            $warn++
        }
    } catch {
        Write-SharmoryDoctorLine "warn" "Remote" "could not fetch latest release from GitHub"
        $warn++
    }

    Write-Output ""
    Write-Output ("  {0} ok  {1} warn  {2} miss" -f $ok, $warn, $miss)
    Write-Output ""
    if (-not $loaded) { return }
}

function Test-SharmoryInteractiveInput {
    try {
        return -not [Console]::IsInputRedirected
    } catch {
        return $false
    }
}

function sharmory {
    param(
        [Parameter(Position = 0)]
        [string]$Command,
        [Parameter(Position = 1, ValueFromRemainingArguments = $true)]
        [string[]]$Rest
    )

    if (-not $Command) {
        if (-not (Test-SharmoryInteractiveInput)) {
            Show-SharmoryUsage
            Write-Output ""
            Show-SharmoryList
            return
        }
        Start-SharmoryHud
        return
    }

    switch ($Command) {
        { $_ -in @("-h", "--help", "help") } {
            $name = if ($Rest -and $Rest.Count -gt 0) { $Rest[0] } else { $null }
            Show-SharmoryHelp $name
        }
        "list" {
            $cat = if ($Rest -and $Rest.Count -gt 0) { $Rest[0] } else { $null }
            Show-SharmoryList $cat
        }
        "search" {
            $q = if ($Rest -and $Rest.Count -gt 0) { $Rest -join " " } else { $null }
            Show-SharmorySearch $q
        }
        "run" {
            if (-not $Rest -or $Rest.Count -eq 0) {
                Write-Output "Usage: sharmory run <name> [args...]"
                return
            }
            $runName = $Rest[0]
            $runArgs = @()
            if ($Rest.Count -gt 1) { $runArgs = $Rest[1..($Rest.Count - 1)] }
            Invoke-SharmoryRun $runName $runArgs
        }
        "doctor" { sharmory-doctor }
        "setup" { sharmory-setup }
        "bench" {
            if ($Rest -and $Rest.Count -gt 0) { sharmory-bench $Rest[0] } else { sharmory-bench }
        }
        default {
            Write-Output "Unknown subcommand: $Command"
            Show-SharmoryUsage
        }
    }
}

if (Get-Command Register-ArgumentCompleter -ErrorAction SilentlyContinue) {
    Register-ArgumentCompleter -CommandName sharmory -ScriptBlock {
        param($wordToComplete, $commandAst, $cursorPosition)
        $tokens = $commandAst.CommandElements
        $count = $tokens.Count
        if ($count -le 1 -or ($count -eq 2 -and $wordToComplete)) {
            @("list", "search", "help", "run", "doctor", "setup", "bench") |
                Where-Object { $_ -like "$wordToComplete*" } |
                ForEach-Object { [System.Management.Automation.CompletionResult]::new($_, $_, "ParameterValue", $_) }
            return
        }
        $sub = $tokens[1].Extent.Text
        if ($sub -in @("help", "run")) {
            Get-SharmoryRegistry | Where-Object { $_.Name -like "$wordToComplete*" } |
                ForEach-Object { [System.Management.Automation.CompletionResult]::new($_.Name, $_.Name, "ParameterValue", $_.Description) }
        } elseif ($sub -eq "list") {
            (Get-SharmoryRegistry | Select-Object -ExpandProperty Category -Unique) |
                Where-Object { $_ -like "$wordToComplete*" } |
                ForEach-Object { [System.Management.Automation.CompletionResult]::new($_, $_, "ParameterValue", $_) }
        }
    }
}

