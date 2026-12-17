#########################################################################
# 1. NAVIGATION & FILES
#########################################################################

# Make a directory and cd into it in one step
# Usage: mkcd <dir>
function mkcd {
    param([Parameter(Mandatory)][string]$Path)
    New-Item -ItemType Directory -Force -Path $Path | Out-Null
    Set-Location $Path
}

# Go up N directory levels (default 1)
# Usage: up [n]
function up {
    param([int]$Levels = 1)
    for ($i = 0; $i -lt $Levels; $i++) { Set-Location .. }
}

# Directory listing with icons/color/sort via eza if installed, else a clean Get-ChildItem view
function lsd {
    if (Get-Command eza -ErrorAction SilentlyContinue) {
        eza --icons --group-directories-first --long --header --git --time-style=long-iso --sort=modified --reverse --color=always @args
    } else {
        Get-ChildItem @args | Sort-Object LastWriteTime -Descending |
            Format-Table Mode, LastWriteTime, Length, Name -AutoSize
    }
}

# Show a file's Windows permissions (ACL) in a readable form
# Usage: permsof <file>
function permsof {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path $Path)) {
        Write-Host "File not found: $Path"
        return
    }
    $acl = Get-Acl $Path
    Write-Host "[File] $Path"
    Write-Host "   Owner: $($acl.Owner)"
    Write-Host ""
    foreach ($access in $acl.Access) {
        Write-Host ("   {0,-30} {1}" -f $access.IdentityReference, $access.FileSystemRights)
    }
}

# Extract common archive formats based on file extension
# Usage: extract <archive-file>
function extract {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path $Path)) {
        Write-Host "File not found: $Path"
        return
    }
    switch -Wildcard ($Path) {
        "*.zip"    { Expand-Archive -Path $Path -DestinationPath . -Force }
        "*.tar.gz" { tar xzf $Path }
        "*.tgz"    { tar xzf $Path }
        "*.tar"    { tar xf $Path }
        "*.7z"     { if (Test-SharmoryDependency 7z) { 7z x $Path } }
        "*.rar"    { if (Test-SharmoryDependency unrar) { unrar x $Path } }
        default    { Write-Host "Unknown archive type." }
    }
}

# Compress a file or directory into a .zip
# Usage: compress <output.zip> <file-or-dir>
function compress {
    param(
        [Parameter(Mandatory)][string]$Output,
        [Parameter(Mandatory)][string]$Source
    )
    Compress-Archive -Path $Source -DestinationPath $Output -Force
}

# Show sizes of items in the current directory, sorted largest first
function duh {
    Get-ChildItem | ForEach-Object {
        $size = if ($_.PSIsContainer) {
            (Get-ChildItem $_.FullName -Recurse -File -ErrorAction SilentlyContinue |
                Measure-Object -Property Length -Sum).Sum
        } else { $_.Length }
        [PSCustomObject]@{ Name = $_.Name; SizeMB = [math]::Round(($size / 1MB), 2) }
    } | Sort-Object SizeMB -Descending | Format-Table -AutoSize
}

# Show sizes of subdirectories in a path, sorted largest first
# Usage: sizeof [path]
function sizeof {
    param([string]$Path = ".")
    Get-ChildItem $Path -Directory | ForEach-Object {
        $size = (Get-ChildItem $_.FullName -Recurse -File -ErrorAction SilentlyContinue |
            Measure-Object -Property Length -Sum).Sum
        [PSCustomObject]@{ Name = $_.Name; SizeMB = [math]::Round(($size / 1MB), 2) }
    } | Sort-Object SizeMB -Descending | Format-Table -AutoSize
}

# Find files above a given size (in MB, default 100) under a directory
# Usage: findbig [sizeMB] [dir]
function findbig {
    param([int]$SizeMB = 100, [string]$Path = ".")
    Get-ChildItem $Path -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Length -gt ($SizeMB * 1MB) } |
        Sort-Object Length -Descending |
        Select-Object FullName, @{N = "SizeMB"; E = { [math]::Round($_.Length / 1MB, 2) } } |
        Format-Table -AutoSize
}

# Find and optionally remove empty directories under a path
# Usage: emptydirs [dir]
function emptydirs {
    param([string]$Path = ".")
    $found = Get-ChildItem $Path -Recurse -Directory -ErrorAction SilentlyContinue |
        Where-Object { (Get-ChildItem $_.FullName -Force | Measure-Object).Count -eq 0 }
    if (-not $found) {
        Write-Host "No empty directories found."
        return
    }
    $found | Select-Object -ExpandProperty FullName
    $confirm = Read-Host "Delete these empty directories? (y/N)"
    if ($confirm -eq "y") { $found | Remove-Item -Force }
}

# Find duplicate files (by SHA256 hash) within a directory
# Usage: dupfind [dir]
function dupfind {
    param([string]$Path = ".")
    Get-ChildItem $Path -Recurse -File -ErrorAction SilentlyContinue |
        Get-FileHash -Algorithm SHA256 |
        Group-Object Hash |
        Where-Object Count -gt 1 |
        ForEach-Object {
            Write-Host "---"
            $_.Group.Path | ForEach-Object { Write-Host $_ }
        }
}

# Create a timestamped backup copy of a file
# Usage: bak <file>
function bak {
    param([Parameter(Mandatory)][string]$Path)
    $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
    Copy-Item $Path "$Path.$stamp.bak"
}

# Copy the current working directory path to the clipboard
function cwd {
    (Get-Location).Path | Set-Clipboard
    (Get-Location).Path
    Write-Host "Copied."
}

# Copy a file's contents to the clipboard
# Usage: clipcopy <file>
function clipcopy {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path $Path)) {
        Write-Host "File not found: $Path"
        return
    }
    Get-Content $Path -Raw | Set-Clipboard
    Write-Host "Copied contents of $Path"
}

# Copy stdin (or a file) to the clipboard — works with pipes: echo foo | clip
# Usage: clip [file]   or   some-command | clip
function clip {
    param([string]$Path)
    if ($Path) {
        if (-not (Test-Path $Path)) { Write-Host "File not found: $Path"; return }
        Get-Content $Path -Raw | Set-Clipboard
        Write-Host "Copied: $Path"
    } else {
        $input | Set-Clipboard
        Write-Host "Copied from stdin."
    }
}

# Interactively cd into a subdirectory picked via fzf
# Usage: fcd
function fcd {
    if (-not (Test-SharmoryDependency fzf)) { return }
    $dir = Get-ChildItem -Recurse -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch '\\\.git(\\|$)' } |
        Select-Object -ExpandProperty FullName |
        fzf --prompt="cd> "
    if ($dir) { Set-Location $dir }
}

# Fuzzy-search file contents and open the matching file in $EDITOR
# Usage: ftext
function ftext {
    if (-not (Test-SharmoryDependency fzf)) { return }
    $line = Get-ChildItem -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch '\\(\.git|node_modules|dist|build)\\' } |
        Select-String -Pattern "" -ErrorAction SilentlyContinue |
        ForEach-Object { "$($_.Path):$($_.LineNumber):$($_.Line)" } |
        fzf --prompt="search> "
    if ($line) {
        $file = ($line -split ":")[0]
        $editor = if ($env:EDITOR) { $env:EDITOR } else { "notepad" }
        & $editor $file
    }
}

# Watch a path and re-run a command on change (requires watchexec or entr via WSL)
# Usage: watchrun <path> <command>
function watchrun {
    param([Parameter(Mandatory)][string]$WatchPath, [Parameter(Mandatory)][string]$Command)
    if (Get-Command watchexec -ErrorAction SilentlyContinue) {
        watchexec --watch $WatchPath -- $Command
    } else {
        Write-Host "[!] 'watchexec' is required for watchrun on Windows."
        Write-Host "    Install: winget install watchexec.watchexec  or  scoop install watchexec"
    }
}

# Recursive tree listing; uses `tree` if present
# Usage: treelist [dir] [depth]
function treelist {
    param([string]$Path = ".", [int]$Depth = 0)
    if (-not (Test-Path $Path)) {
        Write-Host "Not found: $Path"
        return
    }
    if ((Get-Command tree -CommandType Application -ErrorAction SilentlyContinue) -and $Depth -eq 0) {
        tree /F $Path
        return
    }
    $base = (Resolve-Path $Path).Path.TrimEnd("\")
    Get-ChildItem $base -Recurse -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch '\\.git(\\|$)' } |
        ForEach-Object {
            $rel = $_.FullName.Substring($base.Length).TrimStart("\")
            $level = if ($rel) { $rel.Split("\").Count } else { 0 }
            if ($Depth -gt 0 -and $level -gt $Depth) { return }
            Write-Host (("  " * $level) + $_.Name)
        }
}

# Show the N most recently modified files in the current directory tree
# Usage: recent [n]
function recent {
    param([int]$Count = 10)
    Get-ChildItem -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch '\\.git\\' } |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First $Count -ExpandProperty FullName
}

# Swap two filenames using a temp file
# Usage: swap <file-a> <file-b>
function swap {
    param(
        [Parameter(Mandatory)][string]$PathA,
        [Parameter(Mandatory)][string]$PathB
    )
    if (-not (Test-Path $PathA)) { Write-Host "Not found: $PathA"; return }
    if (-not (Test-Path $PathB)) { Write-Host "Not found: $PathB"; return }
    $tmp = "$PathA.$([guid]::NewGuid().ToString('N').Substring(0, 8)).swaptmp"
    Move-Item -LiteralPath $PathA -Destination $tmp
    Move-Item -LiteralPath $PathB -Destination $PathA
    Move-Item -LiteralPath $tmp -Destination $PathB
    Write-Host "Swapped: $PathA <-> $PathB"
}

# Move a file or directory to the Recycle Bin
# Usage: trash <file-or-dir>
function trash {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path $Path)) {
        Write-Host "Not found: $Path"
        return
    }
    $full = (Resolve-Path $Path).Path
    $item = Get-Item -LiteralPath $full
    Add-Type -AssemblyName Microsoft.VisualBasic
    if ($item.PSIsContainer) {
        [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($full, 'OnlyErrorDialogs', 'SendToRecycleBin')
    } else {
        [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($full, 'OnlyErrorDialogs', 'SendToRecycleBin')
    }
    Write-Host "Trashed: $Path"
}

# List files modified within a given time window
# Accepts human units: s, m, h, d, w, mo, y  (e.g. lst 2h, lst 30m, lst 1d)
# Usage: lst <duration>
function lst {
    param([Parameter(Mandatory)][string]$Duration)
    $num = $null; $unit = $null
    if ($Duration -match '^(\d+)(mo)$') {
        $num = [int]$Matches[1]; $unit = "mo"
    } elseif ($Duration -match '^(\d+)([smhdwy])$') {
        $num = [int]$Matches[1]; $unit = $Matches[2]
    } else {
        Write-Host "lst: unrecognised duration '$Duration'. Use e.g. 30s, 10m, 2h, 3d, 1w, 6mo, 1y"
        return
    }
    $seconds = switch ($unit) {
        "s"  { $num }
        "m"  { $num * 60 }
        "h"  { $num * 3600 }
        "d"  { $num * 86400 }
        "w"  { $num * 604800 }
        "mo" { $num * 2592000 }
        "y"  { $num * 31536000 }
    }
    $cutoff = (Get-Date).AddSeconds(-$seconds)
    Get-ChildItem -Recurse -File |
        Where-Object { $_.LastWriteTime -ge $cutoff } |
        Sort-Object FullName |
        ForEach-Object { $_.FullName.Replace((Get-Location).Path + [IO.Path]::DirectorySeparatorChar, './') }
}

# Print file contents with line numbers
# Usage: catn <file>
function catn {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path $Path)) {
        Write-Host "File not found: $Path"
        return
    }
    Get-Content $Path | ForEach-Object { "$($_.ReadCount) $_" }
}

