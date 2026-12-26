#requires -version 5.1
#
# Sharmory for PowerShell — dev-focused functions for your $PROFILE
#
# Add this to your $PROFILE (find its path with: echo $PROFILE):
#   . "$HOME\sharmory\functions.ps1"
#
# Optional tools used if present (all degrade gracefully):
#   git, docker, kubectl, go, node, python, eza, tldr
#
#########################################################################
# 0. INTERNAL HELPERS
#########################################################################

# Current version — bump this on every release
$script:SharmoryVersion = "1.2.0"

if ($MyInvocation.MyCommand.Path) {
    $script:SharmoryFile = $MyInvocation.MyCommand.Path
}

function Test-SharmoryDependency {
    param([string]$Name)
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        Write-Host "[!] '$Name' is required for this command. Install it and try again." -ForegroundColor Yellow
        return $false
    }
    return $true
}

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

#########################################################################
# 2. GIT
#########################################################################

# Undo the last git commit but keep the changes staged
function gitundo {
    git reset --soft HEAD~1
    Write-Host "Last commit undone. Changes are staged."
    git status --short
}

# Find local branches already merged into main/master and offer to delete them
function branchclean {
    $base = git symbolic-ref refs/remotes/origin/HEAD 2>$null
    $base = if ($base) { $base -replace '^refs/remotes/origin/', '' } else { "main" }
    $merged = git branch --merged $base | Where-Object { $_ -notmatch '^\*|main|master' } | ForEach-Object { $_.Trim() }
    if (-not $merged) {
        Write-Host "Nothing to clean."
        return
    }
    Write-Host "Merged branches to delete:"
    $merged | ForEach-Object { Write-Host $_ }
    $confirm = Read-Host "Delete these? (y/N)"
    if ($confirm -eq "y") { $merged | ForEach-Object { git branch -d $_ } }
}

# List local git branches sorted by last commit date (most recent activity first)
function branchage {
    git for-each-ref --sort=-committerdate refs/heads/ `
        --format='%(committerdate:relative)|%(refname:short)' |
        ForEach-Object {
            $parts = $_ -split '\|'
            "{0,-25} {1}" -f $parts[0], $parts[1]
        }
}

# Show today's commits authored by you (since midnight)
function gitlog-today {
    $name = git config user.name
    git log --since=midnight --oneline --author="$name"
}

# Git add + commit + push in one step, with a confirmation prompt if on main/master
# Usage: gacp <commit message>
function gacp {
    param([Parameter(Mandatory)][string]$Message)
    $branch = git branch --show-current
    if ($branch -in @("main", "master")) {
        $confirm = Read-Host "[!] You're on '$branch'. Push directly? (y/N)"
        if ($confirm -ne "y") { Write-Host "Aborted."; return }
    }
    git add -A
    git commit -m $Message
    git push origin $branch
}

# Clone a repo and cd straight into it
# Usage: gclone <repo-url> [dir]
function gclone {
    param([Parameter(Mandatory)][string]$Url, [string]$Dir)
    if ($Dir) {
        git clone $Url $Dir
    } else {
        git clone $Url
    }
    if ($LASTEXITCODE -ne 0) {
        return
    }
    $target = if ($Dir) { $Dir } else { [System.IO.Path]::GetFileNameWithoutExtension($Url.TrimEnd('/')) }
    if (Test-Path $target) {
        Set-Location $target
    } else {
        Write-Warning "Expected directory '$target' not found after clone."
    }
}

# Commit "work in progress" — quick checkpoint commit for uncommitted changes
function gwip {
    git add -A
    git commit -m "WIP: $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
}

# Undo the last WIP commit created by gwip (soft reset, keeps changes staged)
function gunwip {
    $msg = git log -1 --pretty=%B
    if ($msg -like "WIP:*") {
        git reset --soft HEAD~1
        Write-Host "WIP commit undone."
    } else {
        Write-Host "Last commit isn't a WIP commit, aborting."
    }
}

# Delete local remote-tracking branches whose remote counterpart is gone
function gitprune {
    git fetch --prune
    git branch -vv | Select-String ": gone\]" | ForEach-Object {
        $branch = ($_ -split '\s+')[1]
        git branch -d $branch
    }
}

# Diff the current branch against main/master (or a given base)
# Usage: prdiff [base-branch]
function prdiff {
    param([string]$Base = "main")
    git diff "$Base...HEAD"
}

# Show contributor commit counts for the current repo, sorted by count
function gitcontributors {
    git log --format='%aN' | Group-Object | Sort-Object Count -Descending |
        Select-Object Count, Name | Format-Table -AutoSize
}

# Show total size of the .git directory
function gitsize {
    $size = (Get-ChildItem .git -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
    "{0:N2} MB" -f ($size / 1MB)
}

# List files with unresolved merge conflicts
function gitconflicts {
    git diff --name-only --diff-filter=U
}

# Fetch a .gitignore template from gitignore.io and append it to .gitignore
# Usage: gitignore <lang1,lang2,...>  e.g. gitignore go,node,windows
function gitignore {
    param([Parameter(Mandatory)][string]$Langs)
    Invoke-RestMethod "https://www.toptal.com/developers/gitignore/api/$Langs" |
        Out-File -Append -Encoding utf8 .gitignore
    Write-Host "Appended $Langs templates to .gitignore"
}

# Interactive git stash picker — pop, apply, or drop via fzf
function gstash {
    if (-not (Test-SharmoryDependency fzf)) { return }
    $entry = git stash list | fzf --prompt="stash> "
    if (-not $entry) { return }
    $stashRef = ($entry -split ":")[0]
    $action = Read-Host "Action for $stashRef - (p)op  (a)pply  (d)rop  [p/a/d]"
    switch ($action) {
        "p" { git stash pop $stashRef }
        "a" { git stash apply $stashRef }
        "d" { git stash drop $stashRef }
        default { Write-Host "Aborted." }
    }
}

# Interactive rebase N commits
# Usage: grebase [n]
function grebase {
    param([string]$Count)
    if (-not $Count) {
        $Count = Read-Host "How many commits back do you want to rebase?"
    }
    if ($Count -notmatch '^[0-9]+$') {
        Write-Host "Expected a positive integer, got: $Count"
        return
    }
    git rebase -i "HEAD~$Count"
}

# Open the current repo's origin URL in the browser
function gopen {
    $remote = git remote get-url origin 2>$null
    if (-not $remote) {
        Write-Host "No 'origin' remote found."
        return
    }
    $url = $remote.Trim()
    if ($url -match '^git@([^:]+):(.+)$') {
        $url = "https://$($Matches[1])/$($Matches[2])"
    }
    $url = $url -replace '\.git$', ''
    Write-Host "Opening: $url"
    Start-Process $url
}

# Rename a git branch locally and on the remote
# Usage: gitbranch-rename <old-name> <new-name>
function gitbranch-rename {
    param(
        [Parameter(Mandatory)][string]$OldName,
        [Parameter(Mandatory)][string]$NewName
    )
    git branch -m $OldName $NewName
    git push origin --delete $OldName 2>$null
    git push origin -u $NewName
    Write-Host "Renamed '$OldName' -> '$NewName' locally and on remote."
}

# Pretty one-line graph log
function gitlog-graph {
    git log --graph --oneline --decorate --all --color @args
}

# Prune remotes, delete merged branches, tidy Go module if present
function gcleanup {
    Write-Host "==> gitprune"
    gitprune
    Write-Host "==> branchclean"
    branchclean
    if (Test-Path go.mod) {
        Write-Host "==> goclean"
        goclean
    }
    Write-Host "Done."
}

# Interactively pick a branch to switch to via fzf, including remotes
function gswitch {
    if (-not (Test-SharmoryDependency fzf)) { return }
    $branch = git branch -a --format='%(refname:short)' |
        Where-Object { $_ -notmatch 'HEAD' } |
        Sort-Object -Unique |
        fzf --prompt="branch> "
    if (-not $branch) { return }
    $local = $branch -replace '^origin/', ''
    git switch $local 2>$null
    if ($LASTEXITCODE -ne 0) {
        git switch -c $local $branch
    }
}

# Open a PR creation page for the current branch on GitHub/GitLab/Bitbucket
function gpr {
    $remote = git remote get-url origin 2>$null
    if (-not $remote) { Write-Host "No 'origin' remote found."; return }
    $branch = git branch --show-current 2>$null
    if (-not $branch) { Write-Host "Not on a branch."; return }
    $url = $remote.Trim()
    if ($url -match '^git@([^:]+):(.+)$') {
        $url = "https://$($Matches[1])/$($Matches[2])"
    }
    $url = $url -replace '\.git$', ''
    if ($url -match 'github\.com')    { $url = "$url/compare/${branch}?expand=1" }
    elseif ($url -match 'gitlab\.com') { $url = "$url/-/merge_requests/new?merge_request[source_branch]=$branch" }
    elseif ($url -match 'bitbucket\.org') { $url = "$url/pull-requests/new?source=$branch" }
    else                               { $url = "$url/compare/$branch" }
    Write-Host "Opening PR page: $url"
    Start-Process $url
}

# Amend the last commit message without touching the stage
# Usage: gcamend <new message>
function gcamend {
    param([Parameter(Mandatory)][string]$Message)
    git commit --amend --allow-empty -m $Message
}

# Show the N most recently checked-out branches from the reflog
# Usage: grecentbranch [n]
function grecentbranch {
    param([int]$Count = 10)
    git reflog --format='%gs' 2>$null |
        Where-Object { $_ -match 'checkout: moving from .+ to ' } |
        ForEach-Object { ($_ -replace 'checkout: moving from .+ to ', '').Trim() } |
        Select-Object -Unique |
        Select-Object -First $Count
}

# Show what is currently staged (ready to commit)
function gdiffstage {
    git diff --cached
}

# Open the last open pull request for the current branch on GitHub
# Falls back to gpr if gh CLI is not available
# Usage: greview
function greview {
    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
        gpr
        return
    }
    $branch = git branch --show-current 2>$null
    if (-not $branch) { Write-Host "Not on a branch."; return }
    $pr_url = gh pr view $branch --json url -q .url 2>$null
    if ($pr_url) {
        Write-Host "Opening PR: $pr_url"
        Start-Process $pr_url
    } else {
        Write-Host "No open PR found for branch '$branch'. Opening compare URL..."
        gpr
    }
}

# Show per-author commit counts and lines added/deleted for the current repo
# Usage: gstats [–since <date>]
function gstats {
    param([string]$Since)
    $sinceArg = if ($Since) { "--since=$Since" } else { $null }
    Write-Host "Commit counts by author:"
    $args = @('log', '--format=%aN')
    if ($sinceArg) { $args += $sinceArg }
    & git @args |
        Group-Object |
        Sort-Object Count -Descending |
        ForEach-Object { "  {0,5}  {1}" -f $_.Count, $_.Name }

    Write-Host ""
    Write-Host "Lines added / deleted by author:"
    $statsArgs = @('log', '--numstat', '--format=%aN')
    if ($sinceArg) { $statsArgs += $sinceArg }
    $added   = @{}
    $deleted = @{}
    $author  = ""
    & git @statsArgs | ForEach-Object {
        if ($_ -match '^\d') {
            $parts = $_ -split '\s+'
            $added[$author]   = ($added[$author]   -as [int]) + ($parts[0] -as [int])
            $deleted[$author] = ($deleted[$author] -as [int]) + ($parts[1] -as [int])
        } elseif ($_.Trim() -ne '') {
            $author = $_.Trim()
        }
    }
    $added.Keys |
        Sort-Object { $added[$_] } -Descending |
        ForEach-Object { "  {0,-30}  +{1,-8}  -{2}" -f $_, $added[$_], $deleted[$_] }
}

# Archive the current git repo (HEAD) into an archive file
# Extension determines format: .zip (default), .tar, .tar.gz / .tgz
# Usage: gitarchive <name[.ext]>
function gitarchive {
    param([Parameter(Mandatory)][string]$Name)
    if (-not (git rev-parse --git-dir 2>$null)) {
        Write-Host "Not inside a git repository."
        return
    }
    $out = $Name
    $fmt = switch -Wildcard ($Name) {
        "*.tar.gz" { "tar.gz" }
        "*.tgz"    { "tar.gz" }
        "*.tar"    { "tar" }
        "*.zip"    { "zip" }
        default    { $out = "$Name.zip"; "zip" }
    }
    if ($fmt -eq "tar.gz" -or $fmt -eq "tar") {
        git archive --format=$fmt HEAD -o $out
    } else {
        git archive --format=zip HEAD -o $out
    }
    Write-Host "Created: $out"
}


# Create an annotated git tag and push it to origin
# Usage: gtag <tag> [message]
function gtag {
    param(
        [Parameter(Mandatory)][string]$Tag,
        [string]$Message
    )
    if (-not $Message) { $Message = "Release $Tag" }
    git tag -a $Tag -m $Message
    if ($LASTEXITCODE -eq 0) { git push origin $Tag }
}

# Show today's commits with shortstat and net diff summary since midnight
# Usage: gtoday
function gtoday {
    git rev-parse --is-inside-work-tree 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Not inside a git repository."
        return
    }
    git log --since="midnight" --shortstat --oneline
    Write-Host "---"
    git rev-parse --verify -q "@{midnight}" 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) {
        git diff --shortstat "@{midnight}" HEAD
    } else {
        $base = git rev-list -n 1 --before="midnight" HEAD 2>$null
        if ($base) {
            git diff --shortstat $base HEAD
        } else {
            Write-Host "No baseline commit before midnight."
        }
    }
}

# Check or watch GitHub Actions CI status for the current branch
# Usage: ghchecks [--watch]
function ghchecks {
    param([switch]$Watch)
    if (-not (Test-SharmoryDependency gh)) { return }
    if ($Watch) {
        gh run watch
        return
    }
    $branch = (git branch --show-current 2>$null)
    if ($branch) {
        gh run list --branch $branch --limit 5
    } else {
        gh run list --limit 5
    }
}

# Create a GitHub Pull Request for the current branch
# Usage: ghpr [--fill]
function ghpr {
    if (-not (Test-SharmoryDependency gh)) { return }
    gh pr create @args
}

# Fuzzy-pick an open GitHub issue and create a branch for it
# Usage: ghissues
function ghissues {
    if (-not (Test-SharmoryDependency gh)) { return }
    if (-not (Test-SharmoryDependency fzf)) { return }
    $picked = gh issue list --limit 30 | fzf --prompt="issue> "
    if (-not $picked) { return }
    $parts = $picked -split '\s+', 2
    $num = $parts[0] -replace '#', ''
    $title = if ($parts.Count -gt 1) { ($parts[1].ToLower() -replace '[^a-z0-9]+', '-').Trim('-') } else { "" }
    if ($title.Length -gt 40) { $title = $title.Substring(0, 40).TrimEnd('-') }
    $slug = if ($title) { "issue-$num-$title" } else { "issue-$num" }
    git checkout -b $slug
}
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

#########################################################################
# 6. PYTHON
#########################################################################

# Create and activate a Python virtual environment in .\venv
function venvcreate {
    python -m venv venv
    . .\venv\Scripts\Activate.ps1
    Write-Host "Virtualenv created and activated. Run 'deactivate' to exit."
}

# Remove all __pycache__ dirs and .pyc files recursively
function pyclean {
    Get-ChildItem -Recurse -Directory -Filter "__pycache__" -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force
    Get-ChildItem -Recurse -File -Filter "*.pyc" -ErrorAction SilentlyContinue | Remove-Item -Force
    Write-Host "Cleaned Python cache files."
}

# Freeze current environment's packages into requirements.txt
function pyfreeze {
    pip freeze | Out-File -Encoding utf8 requirements.txt
    $count = (Get-Content requirements.txt | Measure-Object -Line).Lines
    Write-Host "Wrote $count packages to requirements.txt"
}

# Show the active Python and pip versions, and whether a venv is active
# Install packages from requirements.txt; does nothing if the file is missing
# Usage: pipinstall
function pipinstall {
    if (-not (Test-Path requirements.txt)) {
        Write-Host "No requirements.txt found in the current directory."
        return
    }
    pip install -r requirements.txt
}

function pyversion {
    $pv  = if (Get-Command python  -EA SilentlyContinue) { python  --version } else { "not found" }
    $pip = if (Get-Command pip     -EA SilentlyContinue) { pip     --version } else { "not found" }
    Write-Host "python : $pv"
    Write-Host "pip    : $pip"
    if ($env:VIRTUAL_ENV) { Write-Host "venv   : $env:VIRTUAL_ENV (active)" }
    else                   { Write-Host "venv   : (none active)" }
}

# Run ruff (preferred) or flake8 for linting, then mypy for type-checking
# Usage: pycheck [path]
function pycheck {
    param([string]$Target = ".")
    $found = $false
    if (Get-Command ruff -EA SilentlyContinue) {
        Write-Host "==> ruff $Target"
        ruff check $Target
        $found = $true
    } elseif (Get-Command flake8 -EA SilentlyContinue) {
        Write-Host "==> flake8 $Target"
        flake8 $Target
        $found = $true
    } elseif (Get-Command pyflakes -EA SilentlyContinue) {
        Write-Host "==> pyflakes $Target"
        pyflakes $Target
        $found = $true
    }
    if (Get-Command mypy -EA SilentlyContinue) {
        Write-Host "==> mypy $Target"
        mypy $Target
        $found = $true
    }
    if (-not $found) { Write-Host "No linter found. Install ruff, flake8, or mypy." }
}

# Run pytest with verbose output
# Usage: pytest-run [args...]
function pytest-run {
    $pt = $null
    if (Get-Command pytest -EA SilentlyContinue) { $pt = "pytest" }
    elseif (Test-Path "venv\Scripts\pytest.exe")  { $pt = "venv\Scripts\pytest.exe" }
    elseif (Test-Path ".venv\Scripts\pytest.exe") { $pt = ".venv\Scripts\pytest.exe" }
    if (-not $pt) { Write-Host "pytest not found. Run: pip install pytest"; return }
    & $pt -v @args
}

# Watch Python files and re-run pytest on change (requires watchexec)
# Usage: pywatch [test-path]
function pywatch {
    param([string]$TestPath = "tests")
    if (Get-Command watchexec -EA SilentlyContinue) {
        watchexec --exts py -- python -m pytest -v $TestPath
    } else {
        Write-Host "[!] Install watchexec to use pywatch."
        Write-Host "    winget install watchexec.watchexec  or  scoop install watchexec"
    }
}

# Show all installed pip packages
function pydeps {
    pip list
}

# Upgrade all packages listed in requirements.txt
function pyupgrade {
    if (-not (Test-Path requirements.txt)) { Write-Host "No requirements.txt found."; return }
    pip install --upgrade -r requirements.txt
}

# Diff the current pip freeze output against requirements.txt
function pyrequirements-diff {
    if (-not (Test-Path requirements.txt)) { Write-Host "No requirements.txt found."; return }
    $frozen  = (pip freeze 2>$null) | Sort-Object
    $current = (Get-Content requirements.txt) | Sort-Object
    $diff = Compare-Object $current $frozen
    if (-not $diff) { Write-Host "No differences found." }
    else {
        $diff | ForEach-Object {
            $sign = if ($_.SideIndicator -eq "=>") { "+" } else { "-" }
            Write-Host "  $sign $($_.InputObject)"
        }
    }
}

# Run a Python script using the venv interpreter if one is present
# Usage: pyrun <script.py> [args...]
function pyrun {
    param([Parameter(Mandatory)][string]$Script)
    $py = "python"
    if ($env:VIRTUAL_ENV) { $py = Join-Path $env:VIRTUAL_ENV "Scripts\python.exe" }
    elseif (Test-Path "venv\Scripts\python.exe")  { $py = "venv\Scripts\python.exe" }
    elseif (Test-Path ".venv\Scripts\python.exe") { $py = ".venv\Scripts\python.exe" }
    & $py $Script @args
}

# Profile a Python script with cProfile and print the top hotspots
# Usage: pyprofile <script.py> [args...]
function pyprofile {
    param([Parameter(Mandatory)][string]$Script)
    python -m cProfile -s cumulative $Script @args | Select-Object -First 30
}

# Create a .venv virtual environment and activate it
# Prefers uv if available
function pyvenv {
    if (Get-Command uv -EA SilentlyContinue) {
        uv venv .venv
    } else {
        python -m venv .venv
    }
    . .venv\Scripts\Activate.ps1
    Write-Host "Virtual environment .venv activated. Run 'deactivate' to exit."
}

#########################################################################
# 7. NETWORKING & APIs
#########################################################################

# Print your public-facing IP address
function myip {
    (Invoke-RestMethod "https://ifconfig.me")
}

# Print your local network IP address
function localip {
    (Get-NetIPAddress -AddressFamily IPv4 |
        Where-Object { $_.InterfaceAlias -notmatch 'Loopback' -and $_.IPAddress -notlike '169.254*' } |
        Select-Object -First 1).IPAddress
}

# Find and kill whatever process is listening on the given port(s)
# Usage: killport <port> [port ...]
function killport {
    param([Parameter(Mandatory)][int[]]$Ports)
    foreach ($port in $Ports) {
        $conns = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
        if (-not $conns) {
            Write-Host "[X] Nothing is listening on port $port."
            continue
        }
        foreach ($conn in $conns) {
            Write-Host "[*] Found process (PID: $($conn.OwningProcess)) using port $port."
            Stop-Process -Id $conn.OwningProcess -Force
            Write-Host "[OK] Port $port is now free."
        }
    }
}

# Show which process is listening on a given TCP port
# Usage: portwho <port>
function portwho {
    param([Parameter(Mandatory)][int]$Port)
    Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
        ForEach-Object {
            $proc = Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue
            [PSCustomObject]@{ Port = $Port; PID = $_.OwningProcess; Process = $proc.ProcessName }
        }
}

# Look up A, CNAME, and MX records for a domain
# Usage: dnscheck <domain>
function dnscheck {
    param([Parameter(Mandatory)][string]$Domain)
    Write-Host "A records:"
    Resolve-DnsName $Domain -Type A -ErrorAction SilentlyContinue | Select-Object -ExpandProperty IPAddress
    Write-Host "`nCNAME:"
    Resolve-DnsName $Domain -Type CNAME -ErrorAction SilentlyContinue | Select-Object -ExpandProperty NameHost
    Write-Host "`nMX records:"
    Resolve-DnsName $Domain -Type MX -ErrorAction SilentlyContinue | Select-Object -ExpandProperty NameExchange
}

# Fetch just the HTTP status code for a URL and describe what it means
# Usage: httpstatus <url>
function httpstatus {
    param([Parameter(Mandatory)][string]$Url)
    try {
        $resp = Invoke-WebRequest -Uri $Url -Method Head -UseBasicParsing -ErrorAction Stop
        $code = [int]$resp.StatusCode
    } catch {
        $code = [int]$_.Exception.Response.StatusCode
    }
    $msg = switch -Regex ($code) {
        '^2' { "OK" }
        '^3' { "Redirect" }
        '401|403' { "Auth/permission issue" }
        '404' { "Not found" }
        '^5' { "Server error" }
        default { "Unknown" }
    }
    Write-Host "$code - $msg"
}

# Hit a URL, pretty-print JSON response, and show timing/status
# Usage: apihit <url>
function apihit {
    param([Parameter(Mandatory)][string]$Url)
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $resp = Invoke-WebRequest -Uri $Url -UseBasicParsing
    $sw.Stop()
    try {
        $resp.Content | ConvertFrom-Json | ConvertTo-Json -Depth 10
    } catch {
        $resp.Content
    }
    Write-Host "`n[Time] $($sw.Elapsed.TotalSeconds)s | status: $($resp.StatusCode)"
}

# Flush the local DNS cache
function flushdns {
    Clear-DnsClientCache
    Write-Host "DNS cache flushed."
}

# Show weather for a location via wttr.in
# Usage: weather [location]
function weather {
    param([string]$Location = "")
    (Invoke-WebRequest "https://wttr.in/$Location" -UseBasicParsing).Content
}

# Quick TCP reachability check on host:port
# Usage: tcpcheck <host> <port>
function tcpcheck {
    param([Parameter(Mandatory)][string]$HostName, [Parameter(Mandatory)][int]$Port)
    $result = Test-NetConnection -ComputerName $HostName -Port $Port -WarningAction SilentlyContinue
    if ($result.TcpTestSucceeded) {
        Write-Host "[OK] ${HostName}:${Port} is reachable"
    } else {
        Write-Host "[X] ${HostName}:${Port} is not reachable"
    }
}

# Shorten a URL using is.gd
# Usage: shorten <url>
function shorten {
    param([Parameter(Mandatory)][string]$Url)
    Invoke-RestMethod ('https://is.gd/create.php?format=simple&url=' + $Url)
}

# Check a domain's TLS certificate expiry date and days remaining
# Usage: certcheck <domain>
function certcheck {
    param([Parameter(Mandatory)][string]$Domain)
    try {
        $req = [Net.HttpWebRequest]::Create("https://$Domain")
        $req.AllowAutoRedirect = $false
        $req.Timeout = 10000
        $resp = $req.GetResponse()
        $resp.Dispose()
        $cert = [Security.Cryptography.X509Certificates.X509Certificate2]$req.ServicePoint.Certificate
        $expiry = [DateTime]::Parse($cert.GetExpirationDateString())
        $days = ($expiry - (Get-Date)).Days
        Write-Host "Expires : $expiry"
        Write-Host "Days remaining: $days"
    } catch {
        Write-Host "Could not retrieve certificate for ${Domain}: $_"
    }
}

# Show TLS certificate chain subject/issuer/expiry for a domain
# Usage: tlscheck <domain>
function tlscheck {
    param([Parameter(Mandatory)][string]$Domain)
    try {
        $req = [Net.HttpWebRequest]::Create("https://$Domain")
        $req.AllowAutoRedirect = $false
        $req.Timeout = 10000
        $null = $req.GetResponse()
        $chain = [Security.Cryptography.X509Certificates.X509Chain]::new()
        $cert  = [Security.Cryptography.X509Certificates.X509Certificate2]$req.ServicePoint.Certificate
        $null  = $chain.Build($cert)
        foreach ($el in $chain.ChainElements) {
            $c = $el.Certificate
            Write-Host ("  Subject : {0}" -f $c.Subject)
            Write-Host ("  Issuer  : {0}" -f $c.Issuer)
            Write-Host ("  Expires : {0}" -f $c.NotAfter)
            Write-Host ""
        }
    } catch {
        Write-Host "Could not retrieve certificate chain for ${Domain}: $_"
    }
}

# Scan a range of TCP ports on a host using Test-NetConnection
# Usage: portscan <host> <start-port> [end-port]
function portscan {
    param(
        [Parameter(Mandatory)][string]$HostName,
        [Parameter(Mandatory)][int]$StartPort,
        [int]$EndPort = 0
    )
    if ($EndPort -eq 0) { $EndPort = $StartPort }
    Write-Host "Scanning $HostName ports $StartPort-$EndPort ..."
    for ($p = $StartPort; $p -le $EndPort; $p++) {
        $result = Test-NetConnection -ComputerName $HostName -Port $p -WarningAction SilentlyContinue
        if ($result.TcpTestSucceeded) {
            Write-Host ("  [open] {0}" -f $p)
        }
    }
    Write-Host "Done."
}

# Look up an IP address's geolocation and ASN via ipinfo.io (no key needed for basic data)
# Usage: ipinfo [ip]   (omit ip for your own public IP)
function ipinfo {
    param([string]$Target = "")
    $url = if ($Target) { "https://ipinfo.io/$Target/json" } else { "https://ipinfo.io/json" }
    try {
        $data = Invoke-RestMethod $url -ErrorAction Stop
        $data | Format-List
    } catch {
        Write-Host "ipinfo request failed: $_"
    }
}

# Send a few pings and print reachability
# Usage: pingcheck <host>
function pingcheck {
    param([Parameter(Mandatory)][string]$HostName)
    Write-Host "Pinging $HostName (5 packets)..."
    Test-Connection -ComputerName $HostName -Count 5 -ErrorAction SilentlyContinue
}

# List Host entries from ~/.ssh/config
function sshconfig {
    $cfg = Join-Path $HOME ".ssh\config"
    if (-not (Test-Path $cfg)) {
        Write-Host "No ~/.ssh/config found."
        return
    }
    $hostName = $null; $hostname = $null; $user = $null; $port = $null
    function Write-SharmorySshHost {
        if ($script:SshHost -and $script:SshHostname) {
            $who = if ($script:SshUser) { "$($script:SshUser)@" } else { "" }
            $p = if ($script:SshPort) { ":$($script:SshPort)" } else { "" }
            Write-Host ("  {0,-20} -> {1}{2}{3}" -f $script:SshHost, $who, $script:SshHostname, $p)
        }
    }
    $script:SshHost = $null; $script:SshHostname = $null; $script:SshUser = $null; $script:SshPort = $null
    Get-Content $cfg | ForEach-Object {
        $line = $_.TrimEnd()
        if ($line -match '^[Hh]ost\s+(\S+)') {
            Write-SharmorySshHost
            $script:SshHost = $Matches[1]
            $script:SshHostname = $null; $script:SshUser = $null; $script:SshPort = $null
        } elseif ($line -match '^\s*HostName\s+(\S+)') {
            $script:SshHostname = $Matches[1]
        } elseif ($line -match '^\s*User\s+(\S+)') {
            $script:SshUser = $Matches[1]
        } elseif ($line -match '^\s*Port\s+(\S+)') {
            $script:SshPort = $Matches[1]
        }
    }
    Write-SharmorySshHost
}

# Show HTTP response headers for a URL
# Usage: headers <url>
function headers {
    param([Parameter(Mandatory)][string]$Url)
    $resp = Invoke-WebRequest -Uri $Url -Method Head -UseBasicParsing
    $resp.Headers.GetEnumerator() | ForEach-Object { "{0}: {1}" -f $_.Key, $_.Value }
}

# Toggle http_proxy / https_proxy env vars
# Usage: proxy on [host:port]  |  proxy off  |  proxy status
function proxy {
    param([string]$Action = "status", [string]$Address)
    switch ($Action) {
        "on" {
            if (-not $Address) { $Address = "http://127.0.0.1:8080" }
            $env:http_proxy = $Address
            $env:https_proxy = $Address
            $env:HTTP_PROXY = $Address
            $env:HTTPS_PROXY = $Address
            $env:no_proxy = "localhost,127.0.0.1,::1"
            $env:NO_PROXY = $env:no_proxy
            Write-Host "Proxy ON -> $Address"
        }
        "off" {
            Remove-Item Env:http_proxy, Env:https_proxy, Env:HTTP_PROXY, Env:HTTPS_PROXY, Env:no_proxy, Env:NO_PROXY -ErrorAction SilentlyContinue
            Write-Host "Proxy OFF."
        }
        "status" {
            $hp = $env:http_proxy; if (-not $hp) { $hp = "<not set>" }
            $hsp = $env:https_proxy; if (-not $hsp) { $hsp = "<not set>" }
            Write-Host "http_proxy  = $hp"
            Write-Host "https_proxy = $hsp"
        }
        default {
            Write-Host "Usage: proxy <on [host:port]|off|status>"
        }
    }
}


# Sync a directory using rsync (or robocopy for local paths on Windows)
# Usage: syncdir <src> <dest>
function syncdir {
    param(
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$Destination
    )
    if (Get-Command rsync -ErrorAction SilentlyContinue) {
        rsync -avz --progress $Source $Destination
    } elseif ($Source -notmatch ':' -and $Destination -notmatch ':') {
        robocopy $Source $Destination /MIR /Z /FFT /NP
    } else {
        Write-Host "[!] 'rsync' is required for remote sync. Install rsync or use scpup." -ForegroundColor Yellow
    }
}

# Copy a file or directory to a remote host via scp
# Usage: scpup <local-path> <user@host:remote-path>
function scpup {
    param(
        [Parameter(Mandatory)][string]$LocalPath,
        [Parameter(Mandatory)][string]$RemoteDest
    )
    if (-not (Test-SharmoryDependency scp)) { return }
    if (Test-Path $LocalPath -PathType Container) {
        scp -r $LocalPath $RemoteDest
    } else {
        scp $LocalPath $RemoteDest
    }
}

# Subnet / CIDR calculator (network, broadcast, netmask, usable range, hosts)
# Usage: cidr <ip/prefix>
function cidr {
    param([Parameter(Mandatory)][string]$Cidr)
    if ($Cidr -notmatch '^(\d+\.\d+\.\d+\.\d+)/(\d+)$') {
        Write-Host "Invalid CIDR (expected IPv4/prefix, e.g. 192.168.1.0/24)"
        return
    }
    $ipStr = $Matches[1]
    $prefix = [int]$Matches[2]
    if ($prefix -lt 0 -or $prefix -gt 32) {
        Write-Host "Invalid prefix length: $prefix"
        return
    }
    $bytes = ([System.Net.IPAddress]::Parse($ipStr)).GetAddressBytes()
    [array]::Reverse($bytes)
    $ipInt = [BitConverter]::ToUInt32($bytes, 0)
    $allOnes = [uint64]4294967295
    $maskInt = if ($prefix -eq 0) { [uint32]0 } else { [uint32](($allOnes -shl (32 - $prefix)) -band $allOnes) }
    $netInt = $ipInt -band $maskInt
    $bcastInt = $netInt -bor ([uint32]($allOnes -bxor [uint64]$maskInt))

    $toIp = {
        param([uint32]$v)
        $b = [BitConverter]::GetBytes($v)
        [array]::Reverse($b)
        ([System.Net.IPAddress]::new($b)).ToString()
    }

    Write-Output ("Network   : {0}/{1}" -f (& $toIp $netInt), $prefix)
    Write-Output ("Netmask   : {0}" -f (& $toIp $maskInt))
    Write-Output ("Broadcast : {0}" -f (& $toIp $bcastInt))
    $total = [math]::Pow(2, 32 - $prefix)
    if ($prefix -le 30) {
        Write-Output ("Usable    : {0} - {1} ({2} hosts)" -f (& $toIp ($netInt + 1)), (& $toIp ($bcastInt - 1)), ($total - 2))
    } else {
        Write-Output ("Addresses : {0}" -f $total)
    }
}

# Compare DNS A record propagation across 1.1.1.1, 8.8.8.8, and 9.9.9.9
# Usage: dnsprop <domain>
function dnsprop {
    param([Parameter(Mandatory)][string]$Domain)
    foreach ($resolver in @("1.1.1.1", "8.8.8.8", "9.9.9.9")) {
        $ans = (Resolve-DnsName -Name $Domain -Type A -Server $resolver -ErrorAction SilentlyContinue |
            Where-Object { $_.IPAddress } | Select-Object -ExpandProperty IPAddress) -join " "
        if (-not $ans) { $ans = "(no A record)" }
        Write-Output ("{0,-10} -> {1}" -f $resolver, $ans)
    }
}

# Open a quick SSH local port-forward tunnel
# Usage: sshtunnel <local-port> <user@host> <remote-port>
function sshtunnel {
    param(
        [Parameter(Mandatory)][int]$LocalPort,
        [Parameter(Mandatory)][string]$TargetHost,
        [Parameter(Mandatory)][int]$RemotePort
    )
    if (-not (Test-SharmoryDependency ssh)) { return }
    Write-Host "Tunneling localhost:$LocalPort -> $TargetHost (127.0.0.1:$RemotePort) [Ctrl+C to stop]..."
    ssh -N -L "${LocalPort}:127.0.0.1:${RemotePort}" $TargetHost
}
#########################################################################
# 8. SECURITY & ENCODING
#########################################################################

# Generate a random base64 password (default 24 bytes)
# Usage: passgen [bytes]
function passgen {
    param([int]$Bytes = 24)
    $rand = New-Object byte[] $Bytes
    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($rand)
    [Convert]::ToBase64String($rand)
}

# Print the contents of your SSH public key(s)
function pubkey {
    Get-ChildItem "$HOME\.ssh\*.pub" -ErrorAction SilentlyContinue | ForEach-Object { Get-Content $_ }
}

# Generate a new ed25519 SSH keypair (requires OpenSSH client, ships with modern Windows)
# Usage: genssh <key-name> [email]
function genssh {
    param([Parameter(Mandatory)][string]$Name, [string]$Email = $Name)
    ssh-keygen -t ed25519 -f "$HOME\.ssh\$Name" -C $Email
}

# Base64 encode/decode text
function b64e {
    param([Parameter(Mandatory)][string]$Text)
    [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($Text))
}
function b64d {
    param([Parameter(Mandatory)][string]$Text)
    [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Text))
}

# URL-encode / URL-decode text
function urlencode {
    param([Parameter(Mandatory)][string]$Text)
    [System.Uri]::EscapeDataString($Text)
}
function urldecode {
    param([Parameter(Mandatory)][string]$Text)
    [System.Uri]::UnescapeDataString($Text)
}

# Compute MD5, SHA1, and SHA256 hashes of a file
# Usage: hashfile <file>
function hashfile {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path $Path)) {
        Write-Host "File not found: $Path"
        return
    }
    Write-Host "MD5:    $((Get-FileHash $Path -Algorithm MD5).Hash)"
    Write-Host "SHA1:   $((Get-FileHash $Path -Algorithm SHA1).Hash)"
    Write-Host "SHA256: $((Get-FileHash $Path -Algorithm SHA256).Hash)"
}

# Generate a random UUID v4
function genuuid {
    [guid]::NewGuid().ToString()
}

# Decode a JWT header and payload (no signature verification)
# Usage: jwtdecode <token>
function jwtdecode {
    param([Parameter(Mandatory)][string]$Token)
    $parts = $Token.Split(".")
    if ($parts.Count -lt 2) {
        Write-Host "Not a JWT."
        return
    }
    function ConvertFrom-SharmoryJwtPart([string]$Part) {
        $s = $Part.Replace("-", "+").Replace("_", "/")
        switch ($s.Length % 4) {
            2 { $s += "==" }
            3 { $s += "=" }
        }
        [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($s))
    }
    Write-Host "=== Header ==="
    $header = ConvertFrom-SharmoryJwtPart $parts[0]
    $payload = ConvertFrom-SharmoryJwtPart $parts[1]
    try { $header | ConvertFrom-Json | ConvertTo-Json -Depth 10 } catch { $header }
    Write-Host "=== Payload ==="
    try { $payload | ConvertFrom-Json | ConvertTo-Json -Depth 10 } catch { $payload }
}

# Lint a .env file for empty values, dupes, unquoted spaces, and plaintext secrets
# Usage: dotenv-check [file]
function dotenv-check {
    param([string]$Path = ".env")
    if (-not (Test-Path $Path)) {
        Write-Host "No such file: $Path"
        return
    }
    $issues = 0
    $seen = @{}
    $lineno = 0
    $script:DotenvIssues = 0
    Get-Content $Path | ForEach-Object {
        $lineno++
        $line = $_
        if ($line -match '^\s*$' -or $line -match '^\s*#') { return }
        if ($line -notmatch '^[A-Za-z_][A-Za-z0-9_]*=') {
            Write-Host ("  [WARN] line {0}: not a valid KEY=value pair: {1}" -f $lineno, $line)
            $script:DotenvIssues++
            return
        }
        $key = $line.Substring(0, $line.IndexOf("="))
        $value = $line.Substring($line.IndexOf("=") + 1)
        if ($seen.ContainsKey($key)) {
            Write-Host ("  [DUPE] line {0}: duplicate key '{1}'" -f $lineno, $key)
            $script:DotenvIssues++
        }
        $seen[$key] = $true
        if ([string]::IsNullOrEmpty($value)) {
            Write-Host ("  [EMPTY] line {0}: '{1}' has no value" -f $lineno, $key)
            $script:DotenvIssues++
            return
        }
        $quoted = ($value.StartsWith('"') -and $value.EndsWith('"')) -or ($value.StartsWith("'") -and $value.EndsWith("'"))
        if (-not $quoted -and $value -match '\s') {
            Write-Host ("  [QUOTE] line {0}: '{1}' value contains spaces but is not quoted" -f $lineno, $key)
            $script:DotenvIssues++
        }
        if ($key -match 'SECRET|PASSWORD|PASSWD|TOKEN|API_KEY|APIKEY|PRIVATE_KEY|AUTH') {
            if (-not $quoted -and $value -notmatch '^\$\{') {
                Write-Host ("  [SECRET] line {0}: '{1}' looks like a secret - consider quoting or using a vault" -f $lineno, $key)
                $script:DotenvIssues++
            }
        }
    }
    $issues = $script:DotenvIssues
    $script:DotenvIssues = 0
    if (-not $issues) {
        Write-Host "  $Path looks clean (no issues found)."
    } else {
        Write-Host ("  {0} issue(s) found in {1}" -f $issues, $Path)
    }
}


# Generate a self-signed TLS certificate and private key for local dev
# Usage: sslgen [domain]   defaults to localhost
function sslgen {
    param([string]$Domain = "localhost")
    if (Get-Command openssl -ErrorAction SilentlyContinue) {
        openssl req -x509 -newkey rsa:2048 -nodes `
            -keyout "$Domain.key" -out "$Domain.crt" `
            -days 365 -subj "/CN=$Domain"
        Write-Host "Generated $Domain.crt and $Domain.key (valid 365 days)"
    } else {
        $cert = New-SelfSignedCertificate -DnsName $Domain, "127.0.0.1" -CertStoreLocation "Cert:\CurrentUser\My" -NotAfter (Get-Date).AddDays(365)
        Export-Certificate -Cert $cert -FilePath "$Domain.cer" | Out-Null
        Write-Host "Generated $Domain.cer (Windows CertStore thumbprint: $($cert.Thumbprint))"
    }
}

# Generate a random hex secret / API key (default 32 bytes = 64 hex chars)
# Usage: randhex [bytes]
function randhex {
    param([int]$Bytes = 32)
    $buf = New-Object byte[] $Bytes
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $rng.GetBytes($buf)
    ($buf | ForEach-Object { $_.ToString("x2") }) -join ""
}
#########################################################################
# 9. SYSTEM & PROCESS
#########################################################################

# Show current physical memory usage
function mem {
    Get-CimInstance Win32_OperatingSystem |
        Select-Object @{N = "TotalGB"; E = { [math]::Round($_.TotalVisibleMemorySize / 1MB, 2) } },
                      @{N = "FreeGB"; E = { [math]::Round($_.FreePhysicalMemory / 1MB, 2) } }
}

# Show a snapshot of current CPU/process activity
function cpu {
    Get-Process | Sort-Object CPU -Descending | Select-Object -First 15 Name, CPU, Id | Format-Table -AutoSize
}

# Show the process tree for a given PID
# Usage: pidtree <pid>
function pidtree {
    param([Parameter(Mandatory)][int]$ProcessId)
    Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -eq $ProcessId -or $_.ParentProcessId -eq $ProcessId } |
        Select-Object ProcessId, ParentProcessId, Name | Format-Table -AutoSize
}

# Print the current date and time
function now {
    Get-Date -Format "yyyy-MM-dd HH:mm:ss"
}

# Simple countdown timer with a beep when done
# Usage: timer <seconds> [label]
function timer {
    param([Parameter(Mandatory)][int]$Seconds, [string]$Label = "Timer")
    for ($s = $Seconds; $s -gt 0; $s--) {
        Write-Host -NoNewline ("`r{0}: {1:D2}:{2:D2} " -f $Label, [int]($s / 60), ($s % 60))
        Start-Sleep -Seconds 1
    }
    Write-Host "`r$Label`: done!            "
    [console]::beep(800, 400)
}

# Disk usage summary for a path
# Usage: diskusage [path]
function diskusage {
    param([string]$Path = ".")
    Write-Host "=== Filesystem usage ==="
    Get-PSDrive -PSProvider FileSystem | Format-Table Name, @{N = "UsedGB"; E = { [math]::Round(($_.Used / 1GB), 2) } }, @{N = "FreeGB"; E = { [math]::Round(($_.Free / 1GB), 2) } } -AutoSize
    Write-Host "=== Largest directories under $Path ==="
    Get-ChildItem $Path -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        $size = (Get-ChildItem $_.FullName -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
        [PSCustomObject]@{ Name = $_.Name; SizeMB = [math]::Round(($size / 1MB), 2) }
    } | Sort-Object SizeMB -Descending | Select-Object -First 20 | Format-Table -AutoSize
}

# Diff two .env files by key
# Usage: envdiff <file1> <file2>
function envdiff {
    param(
        [Parameter(Mandatory)][string]$FileA,
        [Parameter(Mandatory)][string]$FileB
    )
    if (-not (Test-Path $FileA)) { Write-Host "Not found: $FileA"; return }
    if (-not (Test-Path $FileB)) { Write-Host "Not found: $FileB"; return }
    $parse = {
        param($p)
        $h = @{}
        Get-Content $p | ForEach-Object {
            if ($_ -match '^\s*$' -or $_ -match '^\s*#') { return }
            if ($_ -notmatch '^[A-Za-z_][A-Za-z0-9_]*=') { return }
            $h[$_.Substring(0, $_.IndexOf("="))] = $_.Substring($_.IndexOf("=") + 1)
        }
        $h
    }
    $a = & $parse $FileA
    $b = & $parse $FileB
    $changed = 0
    foreach ($k in $a.Keys) {
        if (-not $b.ContainsKey($k)) {
            Write-Host ("  - {0}={1}" -f $k, $a[$k])
            $changed++
        } elseif ($a[$k] -ne $b[$k]) {
            Write-Host ("  ~ {0}: {1} -> {2}" -f $k, $a[$k], $b[$k])
            $changed++
        }
    }
    foreach ($k in $b.Keys) {
        if (-not $a.ContainsKey($k)) {
            Write-Host ("  + {0}={1}" -f $k, $b[$k])
            $changed++
        }
    }
    if ($changed -eq 0) {
        Write-Host "  No differences found."
    } else {
        Write-Host ("  {0} difference(s) between {1} and {2}" -f $changed, $FileA, $FileB)
    }
}

# Listening TCP ports with process name and PID
function ports {
    Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue |
        Sort-Object LocalPort |
        ForEach-Object {
            $proc = Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue
            [PSCustomObject]@{
                Proto   = "TCP"
                Port    = $_.LocalPort
                Process = $proc.ProcessName
                PID     = $_.OwningProcess
            }
        } | Format-Table -AutoSize
}

# One-screen system summary
function sysinfo {
    $os = Get-CimInstance Win32_OperatingSystem
    $cs = Get-CimInstance Win32_ComputerSystem
    $cpuInfo = Get-CimInstance Win32_Processor | Select-Object -First 1
    Write-Host "======================================="
    Write-Host "          System Information"
    Write-Host "======================================="
    Write-Host ("  OS       : {0}" -f $os.Caption)
    Write-Host ("  Version  : {0}" -f $os.Version)
    Write-Host ("  CPU      : {0}" -f $cpuInfo.Name)
    Write-Host ("  Cores    : {0} logical" -f $cs.NumberOfLogicalProcessors)
    Write-Host ("  RAM      : {0:N1} GB total" -f ($cs.TotalPhysicalMemory / 1GB))
    Write-Host ("  Uptime   : {0}" -f (New-TimeSpan -Start $os.LastBootUpTime -End (Get-Date)).ToString())
    Write-Host ""
    Write-Host "  Disk usage:"
    Get-PSDrive -PSProvider FileSystem | ForEach-Object {
        Write-Host ("    {0}: used {1:N1} GB / free {2:N1} GB" -f $_.Name, ($_.Used / 1GB), ($_.Free / 1GB))
    }
}

# Fuzzy-pick a running process and kill it
# Usage: fkill
function fkill {
    if (-not (Test-SharmoryDependency fzf)) { return }
    $selected = Get-Process | ForEach-Object {
        "{0,6}  {1}" -f $_.Id, $_.ProcessName
    } | fzf --prompt="kill> "
    if (-not $selected) { return }
    $pid = ($selected.TrimStart() -split '\s+')[0]
    try {
        Stop-Process -Id $pid -Force -ErrorAction Stop
        Write-Host "Killed PID $pid"
    } catch {
        Write-Host "Failed to kill PID ${pid}: $_"
    }
}

# List all listening ports; flag any bound to 0.0.0.0 / :: as externally exposed
# Usage: openports
function openports {
    "{0,-8} {1,-10} {2,-25} {3}" -f "Proto", "Port", "Process", "Exposure"
    "{0,-8} {1,-10} {2,-25} {3}" -f "-----", "----", "-------", "--------"
    Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | ForEach-Object {
        $addr   = $_.LocalAddress
        $port   = $_.LocalPort
        $expose = if ($addr -in @("0.0.0.0", "::")) { "!! EXPOSED" } else { "localhost" }
        $procName = try {
            (Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue).ProcessName
        } catch { "?" }
        "{0,-8} {1,-10} {2,-25} {3}" -f "TCP", $port, $procName, $expose
    } | Sort-Object { [int]($_ -split '\s+')[1] }
}

# Live CPU load monitor — refreshes every second until Ctrl-C
# Usage: cpuwatch [interval-seconds]
function cpuwatch {
    param([int]$Interval = 1)
    Write-Host "CPU load monitor (Ctrl-C to stop) — refresh every ${Interval}s"
    Write-Host ""
    while ($true) {
        $load = (Get-CimInstance Win32_Processor |
            Measure-Object -Property LoadPercentage -Average).Average
        Write-Host -NoNewline ("`r  CPU busy: {0,3}%   " -f [int]$load)
        Start-Sleep -Seconds $Interval
    }
}

# Live memory usage monitor — refreshes every second until Ctrl-C
# Usage: memwatch [interval-seconds]
function memwatch {
    param([int]$Interval = 1)
    Write-Host "Memory monitor (Ctrl-C to stop) — refresh every ${Interval}s"
    Write-Host ""
    while ($true) {
        $os      = Get-CimInstance Win32_OperatingSystem
        $totalMB = [math]::Round($os.TotalVisibleMemorySize / 1KB, 0)
        $freeMB  = [math]::Round($os.FreePhysicalMemory      / 1KB, 0)
        $usedMB  = $totalMB - $freeMB
        $pct     = [math]::Round(($usedMB / $totalMB) * 100, 0)
        Write-Host -NoNewline ("`r  used {0} MB / total {1} MB ({2}%)   " -f $usedMB, $totalMB, $pct)
        Start-Sleep -Seconds $Interval
    }
}


# Check status of a Windows service
# Usage: svcstatus <service>
function svcstatus {
    param([Parameter(Mandatory)][string]$ServiceName)
    Get-Service -Name $ServiceName -ErrorAction SilentlyContinue | Format-Table Name, Status, StartType -AutoSize
}

# Restart a Windows service
# Usage: svcrestart <service>
function svcrestart {
    param([Parameter(Mandatory)][string]$ServiceName)
    Restart-Service -Name $ServiceName
}

# Show recent Windows Event Log entries for a log/source
# Usage: jlogs <log-or-provider>
function jlogs {
    param([Parameter(Mandatory)][string]$Source)
    Get-WinEvent -LogName Application -MaxEvents 25 -ErrorAction SilentlyContinue |
        Where-Object { $_.ProviderName -like "*$Source*" } |
        Format-Table TimeCreated, LevelDisplayName, Message -AutoSize
}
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
#########################################################################
# 11. CI / JENKINS
# (requires $env:JENKINS_URL, $env:JENKINS_USER, $env:JENKINS_TOKEN to be set)
#########################################################################

function Get-SharmoryJenkinsAuth {
    $pair = "$($env:JENKINS_USER):$($env:JENKINS_TOKEN)"
    $bytes = [System.Text.Encoding]::ASCII.GetBytes($pair)
    @{ Authorization = "Basic $([Convert]::ToBase64String($bytes))" }
}

# Get a CSRF crumb from Jenkins (needed for authenticated POST requests)
function jenk-crumb {
    $resp = Invoke-RestMethod -Uri "$($env:JENKINS_URL)/crumbIssuer/api/json" -Headers (Get-SharmoryJenkinsAuth)
    $resp.crumb
}

# Trigger a build for the given Jenkins job name
# Usage: jenk-build <job-name>
function jenk-build {
    param([Parameter(Mandatory)][string]$Job)
    $crumb = jenk-crumb
    $headers = Get-SharmoryJenkinsAuth
    $headers["Jenkins-Crumb"] = $crumb
    Invoke-RestMethod -Method Post -Uri "$($env:JENKINS_URL)/job/$Job/build" -Headers $headers
}

# Fetch the console log of the last build for a Jenkins job
# Usage: jenk-logs <job-name>
function jenk-logs {
    param([Parameter(Mandatory)][string]$Job)
    Invoke-RestMethod -Uri "$($env:JENKINS_URL)/job/$Job/lastBuild/consoleText" -Headers (Get-SharmoryJenkinsAuth)
}

# List all job names available on the configured Jenkins server
function jenk-jobs {
    $resp = Invoke-RestMethod -Uri "$($env:JENKINS_URL)/api/json" -Headers (Get-SharmoryJenkinsAuth)
    $resp.jobs | Select-Object -ExpandProperty name
}


# List recent GitLab CI pipelines for a project
# Requires $env:GITLAB_TOKEN (and $env:GITLAB_PROJECT_ID or pass [ProjectId])
# Usage: gl-pipelines [project-id]
function gl-pipelines {
    param([string]$ProjectId = $env:GITLAB_PROJECT_ID)
    $base = if ($env:GITLAB_URL) { $env:GITLAB_URL } else { "https://gitlab.com" }
    if (-not $env:GITLAB_TOKEN -or -not $ProjectId) {
        Write-Host "Usage: gl-pipelines [project-id]  (requires GITLAB_TOKEN and GITLAB_PROJECT_ID)"
        return
    }
    $headers = @{ "PRIVATE-TOKEN" = $env:GITLAB_TOKEN }
    $pipes = Invoke-RestMethod -Uri "$base/api/v4/projects/$ProjectId/pipelines?per_page=10" -Headers $headers
    $pipes | Select-Object id, status, ref, web_url | Format-Table -AutoSize
}

# Trigger a GitLab CI pipeline on a branch/ref
# Requires $env:GITLAB_TOKEN (and $env:GITLAB_PROJECT_ID or pass [ProjectId])
# Usage: gl-trigger <ref> [project-id]
function gl-trigger {
    param(
        [Parameter(Mandatory)][string]$Ref,
        [string]$ProjectId = $env:GITLAB_PROJECT_ID
    )
    $base = if ($env:GITLAB_URL) { $env:GITLAB_URL } else { "https://gitlab.com" }
    if (-not $env:GITLAB_TOKEN -or -not $ProjectId) {
        Write-Host "Usage: gl-trigger <ref> [project-id]  (requires GITLAB_TOKEN and GITLAB_PROJECT_ID)"
        return
    }
    $headers = @{ "PRIVATE-TOKEN" = $env:GITLAB_TOKEN }
    Invoke-RestMethod -Method Post -Uri "$base/api/v4/projects/$ProjectId/pipeline?ref=$Ref" -Headers $headers
}
#########################################################################
# 12. SHARMORY MANAGEMENT
#########################################################################

# Update Sharmory to the latest version from GitHub
function sharmory-update {
    $targetDir = Join-Path $HOME "sharmory"
    $baseUrl = "https://raw.githubusercontent.com/hariharen9/sharmory/main"
    Write-Host "Updating Sharmory from GitHub..."
    if (-not (Test-Path $targetDir)) {
        New-Item -ItemType Directory -Force -Path $targetDir | Out-Null
    }
    $failed = $false
    foreach ($f in @("functions.ps1", "functions.zsh", "functions.bash")) {
        try {
            Invoke-WebRequest "$baseUrl/$f" -OutFile (Join-Path $targetDir $f) -UseBasicParsing
            Write-Host "  [ok] $f"
        } catch {
            Write-Host "  [fail] $f — $_"
            $failed = $true
        }
    }
    if (-not $failed) {
        . (Join-Path $targetDir "functions.ps1")
        Write-Host "Sharmory successfully updated and reloaded!"
    } else {
        Write-Host "Update incomplete. Check your connection and try again."
    }
}

#########################################################################
# 12j. AI & DEVELOPER PRODUCTIVITY HELPERS
#########################################################################

# Prompt local Ollama or OpenAI/Gemini API (supports pipeline)
# Usage: ai <prompt> | cat log.txt | ai "explain"
function ai {
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$PromptArgs
    )
    $inputPiped = ""
    if ($input) {
        $inputPiped = ($input | Out-String).Trim()
    }
    $query = ($PromptArgs -join " ").Trim()
    if ($inputPiped -and $query) {
        $fullPrompt = "$query`n`nContext:`n$inputPiped"
    } elseif ($inputPiped) {
        $fullPrompt = $inputPiped
    } elseif ($query) {
        $fullPrompt = $query
    } else {
        Write-Host "Usage: ai <prompt>  or  cat file.txt | ai <instructions>"
        return
    }

    # 1. Local Ollama check
    $ollamaRunning = $false
    try {
        $tags = Invoke-RestMethod -Uri "http://localhost:11434/api/tags" -Method Get -TimeoutSec 1 -ErrorAction Stop
        $ollamaRunning = $true
    } catch { }

    if ($ollamaRunning) {
        $model = if ($env:OLLAMA_MODEL) { $env:OLLAMA_MODEL } `
                 elseif ($tags.models -and $tags.models.Count -gt 0) { $tags.models[0].name } `
                 else { "llama3.2" }
        $body = @{ model = $model; prompt = $fullPrompt; stream = $false } | ConvertTo-Json
        try {
            $resp = Invoke-RestMethod -Uri "http://localhost:11434/api/generate" -Method Post -Body $body -ContentType "application/json" -TimeoutSec 60
            if ($resp -and $resp.response) {
                $resp.response.Trim()
            }
            return
        } catch {
            Write-Warning "Ollama failed: $($_.Exception.Message)"
        }
    }

    # 2. OpenAI check
    if ($env:OPENAI_API_KEY) {
        $body = @{
            model = "gpt-4o-mini"
            messages = @(@{ role = "user"; content = $fullPrompt })
        } | ConvertTo-Json
        try {
            $resp = Invoke-RestMethod -Uri "https://api.openai.com/v1/chat/completions" -Method Post `
                -Headers @{ Authorization = "Bearer $env:OPENAI_API_KEY" } `
                -Body $body -ContentType "application/json" -TimeoutSec 30
            if ($resp -and $resp.choices -and $resp.choices.Count -gt 0 -and $resp.choices[0].message) {
                $resp.choices[0].message.content.Trim()
            }
            return
        } catch {
            Write-Warning "OpenAI failed: $($_.Exception.Message)"
        }
    }

    # 3. Gemini check
    if ($env:GEMINI_API_KEY) {
        $body = @{
            contents = @(@{ parts = @(@{ text = $fullPrompt }) })
        } | ConvertTo-Json -Depth 5
        try {
            $resp = Invoke-RestMethod -Uri "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=$env:GEMINI_API_KEY" `
                -Method Post -Body $body -ContentType "application/json" -TimeoutSec 30
            if ($resp -and $resp.candidates -and $resp.candidates.Count -gt 0 -and $resp.candidates[0].content) {
                $resp.candidates[0].content.parts[0].text.Trim()
            }
            return
        } catch {
            Write-Warning "Gemini failed: $($_.Exception.Message)"
        }
    }

    Write-Host "[!] No AI provider configured." -ForegroundColor Yellow
    Write-Host "    Either start Ollama locally (http://localhost:11434) or set `$env:OPENAI_API_KEY / `$env:GEMINI_API_KEY."
}

# Generate a conventional commit message from staged changes using AI
# Usage: gcommit-ai (or gai)
function gcommit-ai {
    if (-not (git rev-parse --is-inside-work-tree 2>$null)) {
        Write-Host "Not inside a git repository." -ForegroundColor Red
        return
    }
    $diff = git diff --cached
    if (-not $diff) {
        Write-Host "[!] No staged changes found. Stage files with 'git add' first." -ForegroundColor Yellow
        return
    }
    Write-Host "Analyzing staged diff with AI..." -ForegroundColor Cyan
    $prompt = "You are a git assistant. Generate a concise, single-line conventional commit message (e.g. feat(auth): add login form, fix: handle null pointer). Return ONLY the commit message line, without quotes, backticks, or explanation.`n`nDiff:`n$diff"
    $msg = ai $prompt
    if (-not $msg) { return }
    $msg = $msg.Trim("`"").Trim("'").Trim("`r").Trim("`n")
    Write-Host ""
    Write-Host "Proposed commit message:" -ForegroundColor Cyan
    Write-Host "  $msg" -ForegroundColor Green
    Write-Host ""
    $choice = Read-Host "Commit with this message? [y]es / [n]o / [e]dit"
    if ($choice -eq "y" -or $choice -eq "yes") {
        git commit -m $msg
    } elseif ($choice -eq "e" -or $choice -eq "edit") {
        $custom = Read-Host "Enter commit message"
        if ($custom) { git commit -m $custom }
    } else {
        Write-Host "Commit aborted."
    }
}
function gai { gcommit-ai @args }

# List running Ollama models and VRAM usage
# Usage: ollamals
function ollamals {
    if (Get-Command ollama -ErrorAction SilentlyContinue) {
        ollama ps
        return
    }
    try {
        $res = Invoke-RestMethod -Uri "http://localhost:11434/api/ps" -Method Get -TimeoutSec 2 -ErrorAction Stop
        if (-not $res.models -or $res.models.Count -eq 0) {
            Write-Host "No Ollama models currently loaded."
            return
        }
        $res.models | Format-Table name, size, size_vram, expires_at -AutoSize
    } catch {
        Write-Host "Ollama server is not reachable on http://localhost:11434" -ForegroundColor Yellow
    }
}

# Stop or unload a running Ollama model
# Usage: ollamastop [model]
function ollamastop {
    param([string]$Model)
    if (-not $Model) {
        if (Get-Command ollama -ErrorAction SilentlyContinue) {
            $lines = ollama ps | Select-Object -Skip 1
            if (-not $lines) { Write-Host "No models running."; return }
            if (Get-Command fzf -ErrorAction SilentlyContinue) {
                $pick = $lines | fzf --prompt="Stop model> "
                if ($pick) { $Model = ($pick -split '\s+')[0] }
            } else {
                Write-Host "Running models:"
                $lines | ForEach-Object { Write-Host "  $_" }
                $Model = Read-Host "Model to stop"
            }
        }
    }
    if (-not $Model) { return }
    if (Get-Command ollama -ErrorAction SilentlyContinue) {
        ollama stop $Model
    } else {
        $body = @{ model = $Model; keep_alive = 0 } | ConvertTo-Json
        Invoke-RestMethod -Uri "http://localhost:11434/api/generate" -Method Post -Body $body -ContentType "application/json" | Out-Null
    }
    Write-Host "Stopped model: $Model" -ForegroundColor Green
}

# Check CORS response headers for a URL
# Usage: corscheck <url> [origin]
function corscheck {
    param(
        [Parameter(Mandatory = $true, Position = 0)][string]$Url,
        [string]$Origin = "https://example.com"
    )
    Write-Host "Checking CORS for: $Url (Origin: $Origin)" -ForegroundColor Cyan
    try {
        $req = [System.Net.WebRequest]::Create($Url)
        $req.Method = "OPTIONS"
        $req.Headers.Add("Origin", $Origin)
        $req.Headers.Add("Access-Control-Request-Method", "GET")
        $req.Timeout = 10000
        $res = $req.GetResponse()
    } catch [System.Net.WebException] {
        $res = $_.Exception.Response
    } catch {
        Write-Host "Failed to connect to ${Url}: $($_.Exception.Message)" -ForegroundColor Red
        return
    }
    if ($res -and $res.Headers) {
        $corsHeaders = @()
        foreach ($key in $res.Headers.AllKeys) {
            if ($key -match '^Access-Control-') {
                $corsHeaders += [pscustomobject]@{ Header = $key; Value = $res.Headers[$key] }
            }
        }
        if ($corsHeaders.Count -gt 0) {
            Write-Host "CORS headers detected:" -ForegroundColor Green
            $corsHeaders | Format-Table -AutoSize
        } else {
            Write-Host "No Access-Control-* headers returned by server." -ForegroundColor Yellow
        }
    }
}

# Show human-readable time remaining for a JWT token
# Usage: jwtexpire <token>
function jwtexpire {
    param([Parameter(Mandatory = $true, Position = 0)][string]$Token)
    $parts = $Token.Split('.')
    if ($parts.Count -lt 2) {
        Write-Host "Invalid JWT format (expected header.payload.signature)." -ForegroundColor Red
        return
    }
    $payload = $parts[1].Replace('-', '+').Replace('_', '/')
    switch ($payload.Length % 4) { 2 { $payload += '==' } 3 { $payload += '=' } }
    try {
        $bytes = [Convert]::FromBase64String($payload)
        $json = [System.Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
    } catch {
        Write-Host "Could not decode JWT payload." -ForegroundColor Red
        return
    }
    if (-not $json.exp) {
        Write-Host "No 'exp' claim found in JWT payload." -ForegroundColor Yellow
        return
    }
    $expDate = [DateTimeOffset]::FromUnixTimeSeconds([long]$json.exp).LocalDateTime
    $now = [DateTime]::Now
    $diff = $expDate - $now
    if ($diff.TotalSeconds -gt 0) {
        Write-Output ("Valid -- expires in {0}d {1}h {2}m (at {3})" -f $diff.Days, $diff.Hours, $diff.Minutes, $expDate.ToString("yyyy-MM-dd HH:mm:ss"))
    } else {
        $diff = $diff.Duration()
        Write-Output ("Expired -- expired {0}d {1}h {2}m ago (at {3})" -f $diff.Days, $diff.Hours, $diff.Minutes, $expDate.ToString("yyyy-MM-dd HH:mm:ss"))
    }
}

# Spin up a temporary local HTTP listener that dumps incoming webhooks
# Usage: webhook-dump [port]
function webhook-dump {
    param([int]$Port = 8080)
    $prefix = "http://localhost:$Port/"
    $listener = New-Object System.Net.HttpListener
    try {
        $listener.Prefixes.Add($prefix)
        $listener.Start()
    } catch {
        Write-Host "Failed to start listener on ${prefix}: $($_.Exception.Message)" -ForegroundColor Red
        return
    }
    Write-Host "Listening for webhooks on $prefix (Press Ctrl+C to stop)..." -ForegroundColor Cyan
    try {
        while ($listener.IsListening) {
            $context = $listener.GetContext()
            $req = $context.Request
            Write-Host "`n[$([DateTime]::Now.ToString('HH:mm:ss'))] $($req.HttpMethod) $($req.Url.PathAndQuery)" -ForegroundColor Green
            Write-Host "Headers:" -ForegroundColor DarkGray
            foreach ($h in $req.Headers.AllKeys) {
                Write-Host "  ${h}: $($req.Headers[$h])" -ForegroundColor DarkGray
            }
            if ($req.HasEntityBody) {
                $reader = New-Object System.IO.StreamReader($req.InputStream, $req.ContentEncoding)
                $body = $reader.ReadToEnd()
                Write-Host "Body:" -ForegroundColor Cyan
                Write-Host $body
            }
            $response = $context.Response
            $respBytes = [System.Text.Encoding]::UTF8.GetBytes('{"status":"received"}')
            $response.ContentType = "application/json"
            $response.ContentLength64 = $respBytes.Length
            $response.OutputStream.Write($respBytes, 0, $respBytes.Length)
            $response.Close()
        }
    } finally {
        $listener.Stop()
        $listener.Close()
        Write-Host "`nStopped webhook listener."
    }
}

# Kill common rogue dev server ports
# Usage: killdev [extra-ports...]
function killdev {
    param([Parameter(ValueFromRemainingArguments = $true)][int[]]$ExtraPorts)
    $ports = @(3000, 3001, 5173, 8000, 8080)
    if ($ExtraPorts) { $ports += $ExtraPorts }
    $ports = $ports | Select-Object -Unique
    Write-Host "Checking dev ports: $($ports -join ', ')..." -ForegroundColor Cyan
    foreach ($p in $ports) {
        killport $p
    }
}

# Clean heavy developer caches across local projects and tooling
# Usage: devclean
function devclean {
    Write-Host "Scanning for dev caches in current directory..." -ForegroundColor Cyan
    $nm = Get-ChildItem -Directory -Recurse -Depth 3 -Filter "node_modules" -ErrorAction SilentlyContinue
    if ($nm) {
        Write-Host "`nFound $($nm.Count) node_modules folder(s):" -ForegroundColor Yellow
        $nm | ForEach-Object { Write-Host "  $($_.FullName)" }
        $c = Read-Host "Remove these node_modules? (y/N)"
        if ($c -eq "y") { $nm | Remove-Item -Recurse -Force; Write-Host "Removed node_modules." -ForegroundColor Green }
    }
    $pyc = Get-ChildItem -Directory -Recurse -Depth 3 -Filter "__pycache__" -ErrorAction SilentlyContinue
    if ($pyc) {
        Write-Host "`nFound $($pyc.Count) __pycache__ folder(s):" -ForegroundColor Yellow
        $c = Read-Host "Remove __pycache__ folders? (y/N)"
        if ($c -eq "y") { $pyc | Remove-Item -Recurse -Force; Write-Host "Removed __pycache__." -ForegroundColor Green }
    }
    if (Get-Command docker -ErrorAction SilentlyContinue) {
        $c = Read-Host "`nPrune Docker dangling images and build cache? (y/N)"
        if ($c -eq "y") { docker image prune -f; docker builder prune -f }
    }
    Write-Host "`nDone cleaning dev caches." -ForegroundColor Green
}

# Safe project-wide find and replace across text files
# Usage: findreplace <find> <replace> [dir]
function findreplace {
    param(
        [Parameter(Mandatory = $true, Position = 0)][string]$Find,
        [Parameter(Mandatory = $true, Position = 1)][string]$Replace,
        [Parameter(Position = 2)][string]$Path = "."
    )
    $files = Get-ChildItem $Path -Recurse -File -ErrorAction SilentlyContinue | Where-Object {
        $_.FullName -notmatch '[\\/](\.git|node_modules|dist|build|\.venv)[\\/]'
    }
    $matched = @()
    foreach ($f in $files) {
        $content = Get-Content $f.FullName -Raw -ErrorAction SilentlyContinue
        if ($content -and $content.Contains($Find)) {
            $matched += $f
        }
    }
    if ($matched.Count -eq 0) {
        Write-Host "No matches found for '$Find'." -ForegroundColor Yellow
        return
    }
    Write-Host "Found '$Find' in $($matched.Count) file(s):" -ForegroundColor Cyan
    $matched | ForEach-Object { Write-Host "  $($_.FullName)" }
    $confirm = Read-Host "Replace all occurrences with '$Replace'? (y/N)"
    if ($confirm -ne "y") { Write-Host "Aborted."; return }
    foreach ($f in $matched) {
        $content = Get-Content $f.FullName -Raw
        $newContent = $content.Replace($Find, $Replace)
        [System.IO.File]::WriteAllText($f.FullName, $newContent, [System.Text.Encoding]::UTF8)
    }
    Write-Host "Replaced in $($matched.Count) file(s)." -ForegroundColor Green
}

# Convert any text into a clean URL or branch slug
# Usage: slugify "<string>"
function slugify {
    param([Parameter(Mandatory = $true, Position = 0)][string]$Text)
    $slug = ($Text.ToLower() -replace '[^a-z0-9\s-]', '' -replace '[\s_]+', '-' -replace '-+', '-').Trim('-')
    $slug
}

# Line count statistics grouped by file extension
# Usage: codestats [dir]
function codestats {
    param([string]$Path = ".")
    $files = Get-ChildItem $Path -Recurse -File -ErrorAction SilentlyContinue | Where-Object {
        $_.FullName -notmatch '[\\/](\.git|node_modules|dist|build|\.venv)[\\/]' -and $_.Extension
    }
    if (-not $files) { Write-Host "No code files found."; return }
    $stats = $files | Group-Object Extension | ForEach-Object {
        $ext = $_.Name
        $cnt = $_.Count
        $lines = 0
        foreach ($f in $_.Group) {
            $lines += (Get-Content $f.FullName -ReadCount 0 -ErrorAction SilentlyContinue).Count
        }
        [pscustomobject]@{ Extension = $ext; Files = $cnt; Lines = $lines }
    } | Sort-Object Lines -Descending
    Write-Host ("{0,-12} {1,-8} {2,-10}" -f "EXTENSION", "FILES", "LINES")
    Write-Host ("{0,-12} {1,-8} {2,-10}" -f "---------", "-----", "-----")
    $totalLines = 0; $totalFiles = 0
    foreach ($s in $stats) {
        Write-Host ("{0,-12} {1,-8} {2,-10}" -f $s.Extension, $s.Files, $s.Lines)
        $totalLines += $s.Lines; $totalFiles += $s.Files
    }
    Write-Host ("{0,-12} {1,-8} {2,-10}" -f "TOTAL", $totalFiles, $totalLines) -ForegroundColor Cyan
}

# Deduplicate and clean non-existent directories from PATH
# Usage: pathclean
function pathclean {
    $sep = [System.IO.Path]::PathSeparator
    $dirs = $env:PATH -split [regex]::Escape($sep)
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $valid = [System.Collections.Generic.List[string]]::new()
    $removedDup = 0; $removedNonExist = 0
    foreach ($d in $dirs) {
        if ([string]::IsNullOrWhiteSpace($d)) { continue }
        $trimmed = $d.Trim()
        if (-not (Test-Path $trimmed)) { $removedNonExist++; continue }
        if ($seen.Add($trimmed)) { $valid.Add($trimmed) } else { $removedDup++ }
    }
    $env:PATH = $valid -join $sep
    Write-Host "PATH cleaned: removed $removedDup duplicate(s), $removedNonExist non-existent folder(s)." -ForegroundColor Green
}

#########################################################################
# 12a. AWS CLI
#########################################################################

# Show current AWS caller identity and active profile
# Usage: awswho
function awswho {
    if (-not (Test-SharmoryDependency aws)) { return }
    $prof = if ($env:AWS_PROFILE) { $env:AWS_PROFILE } else { "default" }
    Write-Host "Profile: $prof"
    aws sts get-caller-identity
}

# Switch or list AWS_PROFILE from ~/.aws/config and ~/.aws/credentials
# Usage: awsprofile [profile]
function awsprofile {
    param([string]$ProfileName)
    if (-not $ProfileName) {
        $profiles = @()
        $cfg = Join-Path $HOME ".aws\config"
        $creds = Join-Path $HOME ".aws\credentials"
        if (Test-Path $cfg) {
            $profiles += Get-Content $cfg | Where-Object { $_ -match '^\[(?:profile\s+)?([^\]]+)\]' } | ForEach-Object { $Matches[1] }
        }
        if (Test-Path $creds) {
            $profiles += Get-Content $creds | Where-Object { $_ -match '^\[([^\]]+)\]' } | ForEach-Object { $Matches[1] }
        }
        $profiles = $profiles | Select-Object -Unique
        if (-not $profiles) {
            Write-Host "No AWS profiles found in ~/.aws/config or ~/.aws/credentials."
            return
        }
        if (Get-Command fzf -ErrorAction SilentlyContinue) {
            $ProfileName = $profiles | fzf --prompt="aws-profile> "
        } else {
            $profiles | ForEach-Object { Write-Output $_ }
            return
        }
    }
    if (-not $ProfileName) { return }
    $env:AWS_PROFILE = $ProfileName
    Write-Host "AWS_PROFILE=$env:AWS_PROFILE"
}

# List S3 buckets or objects under an S3 path
# Usage: s3ls [s3://bucket/prefix]
function s3ls {
    param([string]$Path)
    if (-not (Test-SharmoryDependency aws)) { return }
    if (-not $Path) { aws s3 ls } else { aws s3 ls $Path }
}

# Sync a local directory with an S3 bucket
# Usage: s3sync <src> <dest>
function s3sync {
    param(
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$Destination
    )
    if (-not (Test-SharmoryDependency aws)) { return }
    aws s3 sync $Source $Destination
}

# List EC2 instances in a compact table
# Usage: ec2ls
function ec2ls {
    if (-not (Test-SharmoryDependency aws)) { return }
    aws ec2 describe-instances `
        --query 'Reservations[].Instances[].[InstanceId,State.Name,InstanceType,PrivateIpAddress,PublicIpAddress,Tags[?Key==`Name`]|[0].Value]' `
        --output table
}

# Start EC2 instance(s) by ID or interactive fzf picker
# Usage: ec2start [instance-id...]
function ec2start {
    param([Parameter(ValueFromRemainingArguments = $true)][string[]]$InstanceIds)
    if (-not (Test-SharmoryDependency aws)) { return }
    if (-not $InstanceIds -or $InstanceIds.Count -eq 0) {
        if (-not (Test-SharmoryDependency fzf)) { Write-Host "Usage: ec2start <instance-id...>"; return }
        $picked = aws ec2 describe-instances --filters "Name=instance-state-name,Values=stopped" `
            --query 'Reservations[].Instances[].[InstanceId,Tags[?Key==`Name`]|[0].Value]' `
            --output text | fzf --multi --prompt="start-ec2> "
        if (-not $picked) { return }
        $InstanceIds = @($picked | ForEach-Object { ($_ -split '\s+')[0] } | Where-Object { $_ })
    }
    aws ec2 start-instances --instance-ids @InstanceIds
}

# Stop EC2 instance(s) by ID or interactive fzf picker
# Usage: ec2stop [instance-id...]
function ec2stop {
    param([Parameter(ValueFromRemainingArguments = $true)][string[]]$InstanceIds)
    if (-not (Test-SharmoryDependency aws)) { return }
    if (-not $InstanceIds -or $InstanceIds.Count -eq 0) {
        if (-not (Test-SharmoryDependency fzf)) { Write-Host "Usage: ec2stop <instance-id...>"; return }
        $picked = aws ec2 describe-instances --filters "Name=instance-state-name,Values=running" `
            --query 'Reservations[].Instances[].[InstanceId,Tags[?Key==`Name`]|[0].Value]' `
            --output text | fzf --multi --prompt="stop-ec2> "
        if (-not $picked) { return }
        $InstanceIds = @($picked | ForEach-Object { ($_ -split '\s+')[0] } | Where-Object { $_ })
    }
    aws ec2 stop-instances --instance-ids @InstanceIds
}

# Follow CloudWatch logs for a log group
# Usage: awslogs <log-group>
function awslogs {
    param([Parameter(Mandatory)][string]$LogGroup)
    if (-not (Test-SharmoryDependency aws)) { return }
    aws logs tail $LogGroup --follow
}
#########################################################################
# 12b. TERRAFORM
#########################################################################

# Initialize a Terraform working directory
# Usage: tfi [args...]
function tfi {
    if (-not (Test-SharmoryDependency terraform)) { return }
    terraform init @args
}

# Preview Terraform execution plan
# Usage: tfp [args...]
function tfp {
    if (-not (Test-SharmoryDependency terraform)) { return }
    terraform plan @args
}

# Apply Terraform changes
# Usage: tfa [args...]
function tfa {
    if (-not (Test-SharmoryDependency terraform)) { return }
    terraform apply @args
}

# Destroy Terraform-managed infrastructure
# Usage: tfd [args...]
function tfd {
    if (-not (Test-SharmoryDependency terraform)) { return }
    terraform destroy @args
}

# Recursively format and validate Terraform configuration
# Usage: tffmt
function tffmt {
    if (-not (Test-SharmoryDependency terraform)) { return }
    terraform fmt -recursive
    if ($LASTEXITCODE -eq 0) { terraform validate }
}

# Print Terraform output values
# Usage: tfout [name]
function tfout {
    param([string]$Name)
    if (-not (Test-SharmoryDependency terraform)) { return }
    if ($Name) { terraform output $Name } else { terraform output }
}

# Switch Terraform workspace (or fuzzy-pick with fzf)
# Usage: tfws [workspace]
function tfws {
    param([string]$Workspace)
    if (-not (Test-SharmoryDependency terraform)) { return }
    if (-not $Workspace) {
        if (-not (Get-Command fzf -ErrorAction SilentlyContinue)) {
            terraform workspace list
            return
        }
        $Workspace = (terraform workspace list | ForEach-Object { $_.Trim('*', ' ') } | Where-Object { $_ }) | fzf --prompt="tf-workspace> "
    }
    if (-not $Workspace) { return }
    terraform workspace select $Workspace
}
#########################################################################
# 13. ORCHESTRATOR — HUD, catalog, doctor
#########################################################################

function Get-SharmoryRegistry {
    @(
        [pscustomobject]@{ Category = "files"; Name = "mkcd"; Description = "Make a directory and cd into it"; Usage = "mkcd <dir>"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "up"; Description = "Go up N directory levels"; Usage = "up [n]"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "lsd"; Description = "List directory (eza if present)"; Usage = "lsd"; Deps = "eza" }
        [pscustomobject]@{ Category = "files"; Name = "fcd"; Description = "Fuzzy cd into a subdirectory"; Usage = "fcd"; Deps = "fzf" }
        [pscustomobject]@{ Category = "files"; Name = "ftext"; Description = "Fuzzy-search file contents and open in editor"; Usage = "ftext"; Deps = "fzf" }
        [pscustomobject]@{ Category = "files"; Name = "permsof"; Description = "Show file permissions by owner/group/other"; Usage = "permsof <file>"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "extract"; Description = "Extract an archive by extension"; Usage = "extract <archive-file>"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "compress"; Description = "Compress a file or directory"; Usage = "compress <output> <path>"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "duh"; Description = "Disk usage of items in the current directory"; Usage = "duh"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "sizeof"; Description = "Sizes of subdirectories, largest first"; Usage = "sizeof [path]"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "findbig"; Description = "Find files above a given size"; Usage = "findbig [size] [dir]"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "emptydirs"; Description = "Find and optionally remove empty directories"; Usage = "emptydirs [dir]"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "dupfind"; Description = "Find duplicate files by hash"; Usage = "dupfind [dir]"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "bak"; Description = "Timestamped backup copy of a file"; Usage = "bak <file>"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "cwd"; Description = "Copy the working directory path to the clipboard"; Usage = "cwd"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "clipcopy"; Description = "Copy a file contents to the clipboard"; Usage = "clipcopy <file>"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "clip"; Description = "Copy stdin or a file to the clipboard"; Usage = "clip [file]"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "watchrun"; Description = "Re-run a command when a path changes"; Usage = "watchrun <path> -- <command...>"; Deps = "entr,fswatch" }
        [pscustomobject]@{ Category = "files"; Name = "treelist"; Description = "Recursive tree listing"; Usage = "treelist [dir] [depth]"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "recent"; Description = "Most recently modified files"; Usage = "recent [n]"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "swap"; Description = "Atomically swap two filenames"; Usage = "swap <file-a> <file-b>"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "trash"; Description = "Move a path to the system trash"; Usage = "trash <file-or-dir>"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "lst"; Description = "List files modified within a time window"; Usage = "lst <duration>"; Deps = "" }
        [pscustomobject]@{ Category = "files"; Name = "catn"; Description = "Print file contents with line numbers"; Usage = "catn <file>"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gitundo"; Description = "Undo last commit, keep changes staged"; Usage = "gitundo"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "branchclean"; Description = "Delete local branches already merged"; Usage = "branchclean"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "branchage"; Description = "Local branches sorted by last commit date"; Usage = "branchage"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gitlog-today"; Description = "Your commits since midnight"; Usage = "gitlog-today"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gacp"; Description = "Add, commit, and push"; Usage = "gacp <commit message>"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gclone"; Description = "Clone a repo and cd into it"; Usage = "gclone <repo-url> [dir]"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gwip"; Description = "Checkpoint commit of uncommitted work"; Usage = "gwip"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gunwip"; Description = "Undo the last gwip commit"; Usage = "gunwip"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gitprune"; Description = "Delete local branches whose remotes are gone"; Usage = "gitprune"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gswitch"; Description = "Fuzzy-switch git branch"; Usage = "gswitch"; Deps = "fzf" }
        [pscustomobject]@{ Category = "git"; Name = "prdiff"; Description = "Diff current branch against a base"; Usage = "prdiff [base-branch]"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gitcontributors"; Description = "Commit counts by author"; Usage = "gitcontributors"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gitsize"; Description = "Size of the .git directory"; Usage = "gitsize"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gitconflicts"; Description = "List unresolved merge conflict files"; Usage = "gitconflicts"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gitignore"; Description = "Append a gitignore.io template"; Usage = "gitignore <lang1,lang2,...>"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gstash"; Description = "Interactive stash picker"; Usage = "gstash"; Deps = "fzf" }
        [pscustomobject]@{ Category = "git"; Name = "grebase"; Description = "Interactive rebase N commits"; Usage = "grebase [n]"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gopen"; Description = "Open the origin remote in a browser"; Usage = "gopen"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gpr"; Description = "Open PR creation page for current branch"; Usage = "gpr"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gitbranch-rename"; Description = "Rename a branch locally and on the remote"; Usage = "gitbranch-rename <old> <new>"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gitlog-graph"; Description = "Pretty one-line graph log"; Usage = "gitlog-graph"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gcleanup"; Description = "Prune remotes, delete merged branches, tidy Go"; Usage = "gcleanup"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "grecentbranch"; Description = "Recently checked-out branches from reflog"; Usage = "grecentbranch [n]"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gcamend"; Description = "Amend last commit message without touching stage"; Usage = "gcamend <new message>"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gdiffstage"; Description = "Show what is currently staged"; Usage = "gdiffstage"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "greview"; Description = "Open the last open PR for the current branch"; Usage = "greview"; Deps = "gh" }
        [pscustomobject]@{ Category = "git"; Name = "gstats"; Description = "Per-author commit counts and lines changed"; Usage = "gstats [--since <date>]"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gitarchive"; Description = "Archive HEAD into a zip/tar/tar.gz (ext = format, default zip)"; Usage = "gitarchive <name[.ext]>"; Deps = "" }
        [pscustomobject]@{ Category = "docker"; Name = "dockernuke"; Description = "Force stop and remove a container"; Usage = "dockernuke <container>"; Deps = "" }
        [pscustomobject]@{ Category = "docker"; Name = "dockerclean-images"; Description = "Remove dangling Docker images"; Usage = "dockerclean-images"; Deps = "" }
        [pscustomobject]@{ Category = "docker"; Name = "dclean"; Description = "Prune unused Docker data"; Usage = "dclean"; Deps = "" }
        [pscustomobject]@{ Category = "docker"; Name = "dockerlogs"; Description = "Tail container logs with timestamps"; Usage = "dockerlogs <container>"; Deps = "" }
        [pscustomobject]@{ Category = "docker"; Name = "dsh"; Description = "Shell into a running container"; Usage = "dsh"; Deps = "fzf" }
        [pscustomobject]@{ Category = "docker"; Name = "dockersizes"; Description = "Human-readable local image sizes"; Usage = "dockersizes"; Deps = "" }
        [pscustomobject]@{ Category = "docker"; Name = "dimages"; Description = "Fuzzy-pick an image to run, inspect, or delete"; Usage = "dimages"; Deps = "fzf" }
        [pscustomobject]@{ Category = "docker"; Name = "denv"; Description = "Print a container environment"; Usage = "denv <container>"; Deps = "" }
        [pscustomobject]@{ Category = "docker"; Name = "dbuild"; Description = "Build an image tagged from the directory name"; Usage = "dbuild [tag]"; Deps = "" }
        [pscustomobject]@{ Category = "docker"; Name = "dstats"; Description = "One-shot container resource usage snapshot"; Usage = "dstats"; Deps = "" }
        [pscustomobject]@{ Category = "docker"; Name = "dcup"; Description = "Bring up docker-compose services"; Usage = "dcup"; Deps = "" }
        [pscustomobject]@{ Category = "docker"; Name = "dcdown"; Description = "Tear down docker-compose services"; Usage = "dcdown"; Deps = "" }
        [pscustomobject]@{ Category = "docker"; Name = "dhealth"; Description = "Health status of all containers"; Usage = "dhealth"; Deps = "" }
        [pscustomobject]@{ Category = "docker"; Name = "dvols"; Description = "Human-readable sizes of Docker volumes"; Usage = "dvols"; Deps = "" }
        [pscustomobject]@{ Category = "docker"; Name = "dports"; Description = "Published port mappings for all containers"; Usage = "dports"; Deps = "" }
        [pscustomobject]@{ Category = "k8s"; Name = "k8sctx"; Description = "Switch kubectl context and namespace"; Usage = "k8sctx"; Deps = "fzf,kubectl" }
        [pscustomobject]@{ Category = "k8s"; Name = "klogs"; Description = "Stream logs from a picked pod"; Usage = "klogs"; Deps = "fzf,kubectl" }
        [pscustomobject]@{ Category = "k8s"; Name = "kexec"; Description = "Exec a shell into a picked pod"; Usage = "kexec"; Deps = "fzf,kubectl" }
        [pscustomobject]@{ Category = "k8s"; Name = "ktop"; Description = "Pods by CPU or memory"; Usage = "ktop [cpu|memory]"; Deps = "kubectl" }
        [pscustomobject]@{ Category = "k8s"; Name = "kevents"; Description = "Namespace events, most recent last"; Usage = "kevents"; Deps = "kubectl" }
        [pscustomobject]@{ Category = "k8s"; Name = "kns"; Description = "Set the current kubectl namespace"; Usage = "kns <namespace>"; Deps = "kubectl" }
        [pscustomobject]@{ Category = "k8s"; Name = "kdesc"; Description = "Describe a picked pod"; Usage = "kdesc"; Deps = "fzf,kubectl" }
        [pscustomobject]@{ Category = "k8s"; Name = "kport"; Description = "Port-forward to a pod"; Usage = "kport <local-port> <pod> <remote-port>"; Deps = "kubectl" }
        [pscustomobject]@{ Category = "k8s"; Name = "krestart"; Description = "Rollout-restart a picked deployment"; Usage = "krestart"; Deps = "fzf,kubectl" }
        [pscustomobject]@{ Category = "k8s"; Name = "kscale"; Description = "Scale a picked deployment"; Usage = "kscale <replicas>"; Deps = "fzf,kubectl" }
        [pscustomobject]@{ Category = "k8s"; Name = "kdel"; Description = "Force-delete a picked stuck pod"; Usage = "kdel"; Deps = "fzf,kubectl" }
        [pscustomobject]@{ Category = "k8s"; Name = "ksecret"; Description = "Decode and print a picked secret"; Usage = "ksecret"; Deps = "fzf,kubectl" }
        [pscustomobject]@{ Category = "k8s"; Name = "kcp"; Description = "Copy a file to/from a picked pod"; Usage = "kcp <local-path> <pod-path>"; Deps = "fzf,kubectl" }
        [pscustomobject]@{ Category = "ruby"; Name = "gemclean"; Description = "Uninstall old/duplicate gem versions"; Usage = "gemclean"; Deps = "gem" }
        [pscustomobject]@{ Category = "ruby"; Name = "rbver"; Description = "Fuzzy-pick and switch Ruby version"; Usage = "rbver"; Deps = "fzf,rbenv or rvm" }
        [pscustomobject]@{ Category = "ruby"; Name = "rboutdated"; Description = "List outdated gems from Gemfile.lock"; Usage = "rboutdated"; Deps = "bundle" }
        [pscustomobject]@{ Category = "ruby"; Name = "rspecf"; Description = "Re-run last-failed RSpec examples"; Usage = "rspecf [args...]"; Deps = "bundle,rspec" }
        [pscustomobject]@{ Category = "java"; Name = "m2size"; Description = "Size of the local Maven repository cache"; Usage = "m2size"; Deps = "" }
        [pscustomobject]@{ Category = "java"; Name = "gradlesize"; Description = "Size of the local Gradle cache"; Usage = "gradlesize"; Deps = "" }
        [pscustomobject]@{ Category = "java"; Name = "jarinfo"; Description = "Inspect a jar manifest and contents"; Usage = "jarinfo <path-to-jar>"; Deps = "unzip" }
        [pscustomobject]@{ Category = "java"; Name = "javaver"; Description = "Fuzzy-pick and switch JAVA_HOME"; Usage = "javaver"; Deps = "fzf,jenv or sdkman" }
        [pscustomobject]@{ Category = "java"; Name = "mvntree"; Description = "Maven dependency tree"; Usage = "mvntree"; Deps = "mvn" }
        [pscustomobject]@{ Category = "db"; Name = "pgc"; Description = "Connect to Postgres (PG* env vars)"; Usage = "pgc"; Deps = "psql" }
        [pscustomobject]@{ Category = "db"; Name = "myc"; Description = "Connect to MySQL (MYSQL_* env vars)"; Usage = "myc"; Deps = "mysql" }
        [pscustomobject]@{ Category = "db"; Name = "redisc"; Description = "Connect to Redis (REDIS_* env vars)"; Usage = "redisc"; Deps = "redis-cli" }
        [pscustomobject]@{ Category = "db"; Name = "pgdump"; Description = "Dump a Postgres database to a .sql file"; Usage = "pgdump <database>"; Deps = "pg_dump" }
        [pscustomobject]@{ Category = "db"; Name = "dbforward"; Description = "Port-forward to a picked k8s service"; Usage = "dbforward <local-port> <remote-port>"; Deps = "fzf,kubectl" }
        [pscustomobject]@{ Category = "dev"; Name = "serve"; Description = "Serve the current directory over HTTP"; Usage = "serve [port]"; Deps = "python3 or npx" }
        [pscustomobject]@{ Category = "dev"; Name = "todogrep"; Description = "Find TODO/FIXME/HACK/XXX comments"; Usage = "todogrep [dir]"; Deps = "" }
        [pscustomobject]@{ Category = "dev"; Name = "basec"; Description = "Convert a number between bases"; Usage = "basec <number>"; Deps = "bc" }
        [pscustomobject]@{ Category = "dev"; Name = "colorconv"; Description = "Convert hex color to RGB or RGB to hex"; Usage = "colorconv <#rrggbb | r g b>"; Deps = "" }
        [pscustomobject]@{ Category = "dev"; Name = "tunnel"; Description = "Open an ngrok tunnel to a local port"; Usage = "tunnel <port>"; Deps = "ngrok" }
        [pscustomobject]@{ Category = "dev"; Name = "bench"; Description = "Time N runs of a command"; Usage = "bench <runs> <command...>"; Deps = "bc" }
        [pscustomobject]@{ Category = "dev"; Name = "diffdir"; Description = "Recursively diff two directories"; Usage = "diffdir <dir-a> <dir-b>"; Deps = "" }
        [pscustomobject]@{ Category = "dev"; Name = "openat"; Description = "Open editor at a file and line"; Usage = "openat <file>[:<line>]"; Deps = "" }
        [pscustomobject]@{ Category = "dev"; Name = "worktree"; Description = "Fuzzy-manage git worktrees"; Usage = "worktree <add|switch|remove>"; Deps = "fzf" }
        [pscustomobject]@{ Category = "dev"; Name = "licensegen"; Description = "Generate a LICENSE file"; Usage = "licensegen <mit|apache2> [author] [year]"; Deps = "" }
        [pscustomobject]@{ Category = "react"; Name = "mkvite"; Description = "Scaffold a Vite+React app"; Usage = "mkvite <app-name> [template]"; Deps = "npx" }
        [pscustomobject]@{ Category = "react"; Name = "vitedev"; Description = "Start the Vite dev server"; Usage = "vitedev"; Deps = "npm" }
        [pscustomobject]@{ Category = "react"; Name = "vitebuild"; Description = "Production build with bundle size report"; Usage = "vitebuild"; Deps = "npm" }
        [pscustomobject]@{ Category = "react"; Name = "viteclean"; Description = "Wipe node_modules/dist and reinstall"; Usage = "viteclean"; Deps = "npm" }
        [pscustomobject]@{ Category = "react"; Name = "reactcomp"; Description = "Scaffold a React component"; Usage = "reactcomp <ComponentName> [dir]"; Deps = "" }
        [pscustomobject]@{ Category = "react"; Name = "viteenv"; Description = "Copy .env.example to .env"; Usage = "viteenv"; Deps = "" }
        [pscustomobject]@{ Category = "react"; Name = "vitelint"; Description = "ESLint + Prettier + TypeScript check"; Usage = "vitelint [--fix]"; Deps = "npm" }
        [pscustomobject]@{ Category = "react"; Name = "mkviteapi"; Description = "Scaffold a companion API folder"; Usage = "mkviteapi [name] [--fastify]"; Deps = "" }
        [pscustomobject]@{ Category = "cron"; Name = "cronlist"; Description = "List crontab entries"; Usage = "cronlist"; Deps = "" }
        [pscustomobject]@{ Category = "cron"; Name = "cronadd"; Description = "Append a new cron job"; Usage = 'cronadd "<schedule>" "<command>"'; Deps = "" }
        [pscustomobject]@{ Category = "cron"; Name = "cronrm"; Description = "Fuzzy-remove a cron job"; Usage = "cronrm"; Deps = "fzf" }
        [pscustomobject]@{ Category = "cron"; Name = "cronedit"; Description = "Open crontab in editor"; Usage = "cronedit"; Deps = "" }
        [pscustomobject]@{ Category = "cron"; Name = "cronhuman"; Description = "Translate cron expression to English"; Usage = 'cronhuman "<schedule>"'; Deps = "" }
        [pscustomobject]@{ Category = "cron"; Name = "cronnext"; Description = "Show next N run times for a cron expression"; Usage = 'cronnext "<schedule>" [count]'; Deps = "python3" }
        [pscustomobject]@{ Category = "api"; Name = "apiwatch"; Description = "Poll an endpoint and log status + time"; Usage = "apiwatch <url> [interval]"; Deps = "curl" }
        [pscustomobject]@{ Category = "api"; Name = "apimock"; Description = "Spin up a local mock JSON API server"; Usage = "apimock <file.json> [port]"; Deps = "npx" }
        [pscustomobject]@{ Category = "api"; Name = "apidiff"; Description = "Diff two JSON API responses"; Usage = "apidiff <a> <b>"; Deps = "jq" }
        [pscustomobject]@{ Category = "api"; Name = "curltime"; Description = "Detailed HTTP timing breakdown"; Usage = "curltime <url>"; Deps = "curl" }
        [pscustomobject]@{ Category = "api"; Name = "openapipp"; Description = "Validate and lint an OpenAPI spec"; Usage = "openapipp <spec-file>"; Deps = "npx" }
        [pscustomobject]@{ Category = "env"; Name = "envgen"; Description = "Generate .env.example from .env"; Usage = "envgen [src] [out]"; Deps = "" }
        [pscustomobject]@{ Category = "env"; Name = "envrequire"; Description = "Assert required env vars are set"; Usage = "envrequire VAR1 VAR2 ..."; Deps = "" }
        [pscustomobject]@{ Category = "env"; Name = "envexport"; Description = "Print export statements from a .env file"; Usage = "envexport [file]"; Deps = "" }
        [pscustomobject]@{ Category = "env"; Name = "envmask"; Description = "Print .env with secret values masked"; Usage = "envmask [file]"; Deps = "" }
        [pscustomobject]@{ Category = "env"; Name = "envsync"; Description = "Compare .env against .env.example"; Usage = "envsync [env] [example]"; Deps = "" }
        [pscustomobject]@{ Category = "go"; Name = "covreport"; Description = "Go tests with HTML coverage report"; Usage = "covreport"; Deps = "" }
        [pscustomobject]@{ Category = "go"; Name = "gomodwhy"; Description = "Why a module is in the Go graph"; Usage = "gomodwhy <module-path>"; Deps = "" }
        [pscustomobject]@{ Category = "go"; Name = "goclean"; Description = "gofmt, vet, and mod tidy"; Usage = "goclean"; Deps = "" }
        [pscustomobject]@{ Category = "go"; Name = "goupdate"; Description = "Upgrade Go module dependencies"; Usage = "goupdate"; Deps = "" }
        [pscustomobject]@{ Category = "go"; Name = "gobench"; Description = "Run Go benchmarks with memory stats"; Usage = "gobench [pattern]"; Deps = "" }
        [pscustomobject]@{ Category = "go"; Name = "gonew"; Description = "Scaffold a minimal Go module"; Usage = "gonew <module-path>"; Deps = "" }
        [pscustomobject]@{ Category = "go"; Name = "gowatch"; Description = "Re-run Go tests on save"; Usage = "gowatch"; Deps = "entr" }
        [pscustomobject]@{ Category = "go"; Name = "gorace"; Description = "Run Go tests with the race detector"; Usage = "gorace [./...]"; Deps = "" }
        [pscustomobject]@{ Category = "go"; Name = "gobuild"; Description = "Build a Go binary from the current module"; Usage = "gobuild [output]"; Deps = "" }
        [pscustomobject]@{ Category = "go"; Name = "goxbuild"; Description = "Cross-compile a Go binary"; Usage = "goxbuild <GOOS> <GOARCH> [output]"; Deps = "" }
        [pscustomobject]@{ Category = "go"; Name = "gocover-func"; Description = "Coverage breakdown per function"; Usage = "gocover-func"; Deps = "" }
        [pscustomobject]@{ Category = "go"; Name = "goenv"; Description = "Show Go environment variables"; Usage = "goenv"; Deps = "" }
        [pscustomobject]@{ Category = "go"; Name = "golist"; Description = "List all packages in the module"; Usage = "golist"; Deps = "" }
        [pscustomobject]@{ Category = "go"; Name = "goversion"; Description = "Go version and key paths"; Usage = "goversion"; Deps = "" }
        [pscustomobject]@{ Category = "go"; Name = "gotest"; Description = "Run go test -v"; Usage = "gotest [./...]"; Deps = "" }
        [pscustomobject]@{ Category = "go"; Name = "gomod-name"; Description = "Print the module name from go.mod"; Usage = "gomod-name"; Deps = "" }
        [pscustomobject]@{ Category = "go"; Name = "govscan"; Description = "Scan dependencies for vulnerabilities"; Usage = "govscan"; Deps = "govulncheck" }
        [pscustomobject]@{ Category = "go"; Name = "goimpl"; Description = "Show go doc (or guru implements) for a type"; Usage = "goimpl <TypeName>"; Deps = "" }
        [pscustomobject]@{ Category = "node"; Name = "npmclean"; Description = "Delete node_modules + lockfile and reinstall (npm/yarn/pnpm)"; Usage = "npmclean"; Deps = "" }
        [pscustomobject]@{ Category = "node"; Name = "npmscripts"; Description = "List package.json scripts"; Usage = "npmscripts"; Deps = "jq" }
        [pscustomobject]@{ Category = "node"; Name = "npmoutdated"; Description = "Show outdated npm dependencies"; Usage = "npmoutdated"; Deps = "" }
        [pscustomobject]@{ Category = "node"; Name = "npmsize"; Description = "Size of node_modules"; Usage = "npmsize"; Deps = "" }
        [pscustomobject]@{ Category = "node"; Name = "nodeversion"; Description = "Node.js, npm, yarn, and pnpm versions"; Usage = "nodeversion"; Deps = "" }
        [pscustomobject]@{ Category = "node"; Name = "nvmuse"; Description = "Switch Node version via nvm or fnm"; Usage = "nvmuse <version>"; Deps = "nvm,fnm" }
        [pscustomobject]@{ Category = "node"; Name = "tscheck"; Description = "TypeScript type-check (no emit)"; Usage = "tscheck"; Deps = "tsc" }
        [pscustomobject]@{ Category = "node"; Name = "npxrun"; Description = "Run a package with npx"; Usage = "npxrun <package> [args...]"; Deps = "" }
        [pscustomobject]@{ Category = "node"; Name = "npmglobal"; Description = "List global npm packages"; Usage = "npmglobal"; Deps = "" }
        [pscustomobject]@{ Category = "node"; Name = "npmlink"; Description = "Link this package globally or into a project"; Usage = "npmlink [target-dir]"; Deps = "" }
        [pscustomobject]@{ Category = "node"; Name = "noderepl"; Description = "Node REPL with project node_modules on path"; Usage = "noderepl"; Deps = "" }
        [pscustomobject]@{ Category = "node"; Name = "npmaudit"; Description = "Run npm audit"; Usage = "npmaudit"; Deps = "" }
        [pscustomobject]@{ Category = "node"; Name = "nodeinfo"; Description = "Summary of the current Node project"; Usage = "nodeinfo"; Deps = "" }
        [pscustomobject]@{ Category = "node"; Name = "npmdedup"; Description = "Deduplicate the npm dependency tree"; Usage = "npmdedup"; Deps = "" }
        [pscustomobject]@{ Category = "node"; Name = "npmwatch"; Description = "Watch files and re-run an npm script"; Usage = "npmwatch [script]"; Deps = "nodemon,entr" }
        [pscustomobject]@{ Category = "python"; Name = "venvcreate"; Description = "Create and activate ./venv"; Usage = "venvcreate"; Deps = "" }
        [pscustomobject]@{ Category = "python"; Name = "pyclean"; Description = "Remove __pycache__ and .pyc files"; Usage = "pyclean"; Deps = "" }
        [pscustomobject]@{ Category = "python"; Name = "pyfreeze"; Description = "Write requirements.txt from pip freeze"; Usage = "pyfreeze"; Deps = "" }
        [pscustomobject]@{ Category = "python"; Name = "pipinstall"; Description = "pip install -r requirements.txt"; Usage = "pipinstall"; Deps = "" }
        [pscustomobject]@{ Category = "python"; Name = "pyversion"; Description = "Python/pip versions and active venv"; Usage = "pyversion"; Deps = "" }
        [pscustomobject]@{ Category = "python"; Name = "pycheck"; Description = "Lint with ruff/flake8 and type-check with mypy"; Usage = "pycheck [path]"; Deps = "ruff,flake8,mypy" }
        [pscustomobject]@{ Category = "python"; Name = "pytest-run"; Description = "Run pytest -v"; Usage = "pytest-run [args...]"; Deps = "pytest" }
        [pscustomobject]@{ Category = "python"; Name = "pywatch"; Description = "Watch .py files and re-run pytest"; Usage = "pywatch [test-path]"; Deps = "entr,watchexec" }
        [pscustomobject]@{ Category = "python"; Name = "pydeps"; Description = "List installed pip packages"; Usage = "pydeps"; Deps = "" }
        [pscustomobject]@{ Category = "python"; Name = "pyupgrade"; Description = "Upgrade packages from requirements.txt"; Usage = "pyupgrade"; Deps = "" }
        [pscustomobject]@{ Category = "python"; Name = "pyrequirements-diff"; Description = "Diff pip freeze against requirements.txt"; Usage = "pyrequirements-diff"; Deps = "" }
        [pscustomobject]@{ Category = "python"; Name = "pyrun"; Description = "Run a script via the active venv python"; Usage = "pyrun <script.py> [args...]"; Deps = "" }
        [pscustomobject]@{ Category = "python"; Name = "pyprofile"; Description = "Profile a script with cProfile"; Usage = "pyprofile <script.py> [args...]"; Deps = "" }
        [pscustomobject]@{ Category = "python"; Name = "pyvenv"; Description = "Create .venv and activate (uv if available)"; Usage = "pyvenv"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "myip"; Description = "Public-facing IP address"; Usage = "myip"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "localip"; Description = "Local network IP address"; Usage = "localip"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "killport"; Description = "Kill whatever is listening on a port"; Usage = "killport <port> [port ...]"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "portwho"; Description = "Process listening on a TCP port"; Usage = "portwho <port>"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "certcheck"; Description = "TLS certificate expiry for a domain"; Usage = "certcheck <domain>"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "dnscheck"; Description = "A, CNAME, and MX records"; Usage = "dnscheck <domain>"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "httpstatus"; Description = "HTTP status code for a URL"; Usage = "httpstatus <url>"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "apihit"; Description = "GET a URL, pretty-print JSON, show timing"; Usage = "apihit <url> [curl-args...]"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "flushdns"; Description = "Flush the local DNS cache"; Usage = "flushdns"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "weather"; Description = "Weather via wttr.in"; Usage = "weather [location]"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "tcpcheck"; Description = "TCP reachability check"; Usage = "tcpcheck <host> <port>"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "shorten"; Description = "Shorten a URL with is.gd"; Usage = "shorten <url>"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "tlscheck"; Description = "Full TLS cert chain info for a domain"; Usage = "tlscheck <domain>"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "portscan"; Description = "Scan a TCP port range (pure /dev/tcp)"; Usage = "portscan <host> <start> [end]"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "ipinfo"; Description = "IP geolocation and ASN via ipinfo.io"; Usage = "ipinfo [ip]"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "pingcheck"; Description = "Five pings with a short summary"; Usage = "pingcheck <host>"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "sshconfig"; Description = "Host entries from ~/.ssh/config"; Usage = "sshconfig"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "headers"; Description = "HTTP response headers"; Usage = "headers <url>"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "proxy"; Description = "Toggle http(s)_proxy env vars"; Usage = "proxy <on [host:port]|off|status>"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "speed"; Description = "Internet speed test (speedtest-cli, fast, or curl fallback)"; Usage = "speed"; Deps = "speedtest-cli,fast" }
        [pscustomobject]@{ Category = "net"; Name = "sshcopy"; Description = "Copy SSH public key to a remote host"; Usage = "sshcopy <user@host> [identity-file]"; Deps = "" }
        [pscustomobject]@{ Category = "security"; Name = "passgen"; Description = "Random base64 password"; Usage = "passgen [bytes]"; Deps = "" }
        [pscustomobject]@{ Category = "security"; Name = "pubkey"; Description = "Print SSH public keys"; Usage = "pubkey"; Deps = "" }
        [pscustomobject]@{ Category = "security"; Name = "genssh"; Description = "Generate an ed25519 SSH keypair"; Usage = "genssh <key-name> [email]"; Deps = "" }
        [pscustomobject]@{ Category = "security"; Name = "b64e"; Description = "Base64-encode text"; Usage = "b64e <text>"; Deps = "" }
        [pscustomobject]@{ Category = "security"; Name = "b64d"; Description = "Base64-decode text"; Usage = "b64d <base64-text>"; Deps = "" }
        [pscustomobject]@{ Category = "security"; Name = "urlencode"; Description = "URL-encode text"; Usage = "urlencode <text>"; Deps = "" }
        [pscustomobject]@{ Category = "security"; Name = "urldecode"; Description = "URL-decode text"; Usage = "urldecode <text>"; Deps = "" }
        [pscustomobject]@{ Category = "security"; Name = "hashfile"; Description = "MD5, SHA1, and SHA256 of a file"; Usage = "hashfile <file>"; Deps = "" }
        [pscustomobject]@{ Category = "security"; Name = "genuuid"; Description = "Random UUID v4"; Usage = "genuuid"; Deps = "" }
        [pscustomobject]@{ Category = "security"; Name = "jwtdecode"; Description = "Decode a JWT header and payload"; Usage = "jwtdecode <token>"; Deps = "" }
        [pscustomobject]@{ Category = "security"; Name = "dotenv-check"; Description = "Lint a .env file"; Usage = "dotenv-check [file]"; Deps = "" }
        [pscustomobject]@{ Category = "system"; Name = "mem"; Description = "Physical memory usage"; Usage = "mem"; Deps = "" }
        [pscustomobject]@{ Category = "system"; Name = "cpu"; Description = "Snapshot of CPU/process activity"; Usage = "cpu"; Deps = "" }
        [pscustomobject]@{ Category = "system"; Name = "pidtree"; Description = "Process tree for a PID"; Usage = "pidtree <pid>"; Deps = "" }
        [pscustomobject]@{ Category = "system"; Name = "fkill"; Description = "Fuzzy-pick a process and kill it"; Usage = "fkill"; Deps = "fzf" }
        [pscustomobject]@{ Category = "system"; Name = "now"; Description = "Current date and time"; Usage = "now"; Deps = "" }
        [pscustomobject]@{ Category = "system"; Name = "timer"; Description = "Countdown timer"; Usage = "timer <seconds> [label]"; Deps = "" }
        [pscustomobject]@{ Category = "system"; Name = "diskusage"; Description = "Disk usage via ncdu or df/du"; Usage = "diskusage [path]"; Deps = "" }
        [pscustomobject]@{ Category = "system"; Name = "envdiff"; Description = "Diff two .env files by key"; Usage = "envdiff <file1> <file2>"; Deps = "" }
        [pscustomobject]@{ Category = "system"; Name = "ports"; Description = "Listening TCP/UDP ports"; Usage = "ports"; Deps = "" }
        [pscustomobject]@{ Category = "system"; Name = "sysinfo"; Description = "One-screen system summary"; Usage = "sysinfo"; Deps = "" }
        [pscustomobject]@{ Category = "system"; Name = "openports"; Description = "Listening ports flagged by exposure"; Usage = "openports"; Deps = "" }
        [pscustomobject]@{ Category = "system"; Name = "cpuwatch"; Description = "Live CPU load monitor"; Usage = "cpuwatch [interval-seconds]"; Deps = "" }
        [pscustomobject]@{ Category = "system"; Name = "memwatch"; Description = "Live memory usage monitor"; Usage = "memwatch [interval-seconds]"; Deps = "" }
        [pscustomobject]@{ Category = "prod"; Name = "note"; Description = "Append or view notes in ~/notes"; Usage = "note <text|today|list|search <text>>"; Deps = "" }
        [pscustomobject]@{ Category = "prod"; Name = "jsonpp"; Description = "Pretty-print a JSON file"; Usage = "jsonpp <file>"; Deps = "jq" }
        [pscustomobject]@{ Category = "prod"; Name = "envload"; Description = "Load a .env file into the shell"; Usage = "envload [file]"; Deps = "" }
        [pscustomobject]@{ Category = "prod"; Name = "ffind"; Description = "Find files by name or search contents"; Usage = "ffind <text> | ffind -f <filename>"; Deps = "" }
        [pscustomobject]@{ Category = "prod"; Name = "cheat"; Description = "tldr or man for a command"; Usage = "cheat <command>"; Deps = "tldr" }
        [pscustomobject]@{ Category = "prod"; Name = "calc"; Description = "Command-line calculator"; Usage = "calc <expression>"; Deps = "" }
        [pscustomobject]@{ Category = "prod"; Name = "qr"; Description = "QR code in the terminal"; Usage = "qr <text>"; Deps = "" }
        [pscustomobject]@{ Category = "prod"; Name = "todo"; Description = "Append or list entries in ~/todo.md"; Usage = "todo [text]"; Deps = "" }
        [pscustomobject]@{ Category = "prod"; Name = "mkproject"; Description = "Scaffold a project directory"; Usage = "mkproject <name> [go|node|python]"; Deps = "" }
        [pscustomobject]@{ Category = "prod"; Name = "epoch"; Description = "Unix epoch and human datetime"; Usage = "epoch [epoch|date]"; Deps = "" }
        [pscustomobject]@{ Category = "prod"; Name = "diffjson"; Description = "Semantic diff of two JSON files"; Usage = "diffjson <file-a> <file-b>"; Deps = "jq" }
        [pscustomobject]@{ Category = "prod"; Name = "retry"; Description = "Retry a command with exponential backoff"; Usage = "retry <max-attempts> <command> [args...]"; Deps = "" }
        [pscustomobject]@{ Category = "prod"; Name = "hist"; Description = "Fuzzy-search shell history and paste selection"; Usage = "hist"; Deps = "fzf" }
        [pscustomobject]@{ Category = "prod"; Name = "mktemplate"; Description = "Create project from a user template"; Usage = "mktemplate <template> <project>"; Deps = "" }
        [pscustomobject]@{ Category = "prod"; Name = "envswitch"; Description = "Load a named env profile"; Usage = "envswitch [profile-name]"; Deps = "" }
        [pscustomobject]@{ Category = "prod"; Name = "alias-list"; Description = "List user-defined aliases in a neat table"; Usage = "alias-list [pattern]"; Deps = "" }
        [pscustomobject]@{ Category = "jenkins"; Name = "jenk-crumb"; Description = "Jenkins CSRF crumb"; Usage = "jenk-crumb"; Deps = "jq" }
        [pscustomobject]@{ Category = "jenkins"; Name = "jenk-build"; Description = "Trigger a Jenkins job build"; Usage = "jenk-build <job-name>"; Deps = "" }
        [pscustomobject]@{ Category = "jenkins"; Name = "jenk-logs"; Description = "Console log of the last Jenkins build"; Usage = "jenk-logs <job-name>"; Deps = "" }
        [pscustomobject]@{ Category = "jenkins"; Name = "jenk-jobs"; Description = "List Jenkins job names"; Usage = "jenk-jobs"; Deps = "jq" }
        [pscustomobject]@{ Category = "meta"; Name = "sharmory"; Description = "Interactive catalog and dispatcher"; Usage = "sharmory [list|help|run|doctor]"; Deps = "" }
        [pscustomobject]@{ Category = "meta"; Name = "sharmory-doctor"; Description = "Environment health check"; Usage = "sharmory doctor"; Deps = "" }
        [pscustomobject]@{ Category = "meta"; Name = "sharmory-setup"; Description = "Install optional CLI tools (fzf, jq, ...)"; Usage = "sharmory-setup"; Deps = "" }
        [pscustomobject]@{ Category = "meta"; Name = "sharmory-bench"; Description = "Measure Sharmory source time in a clean shell"; Usage = "sharmory-bench [runs]"; Deps = "" }
        [pscustomobject]@{ Category = "meta"; Name = "sharmory-update"; Description = "Download the latest Sharmory from GitHub"; Usage = "sharmory-update"; Deps = "" }
        [pscustomobject]@{ Category = "ai"; Name = "ai"; Description = "Prompt local Ollama or OpenAI/Gemini API (supports pipes)"; Usage = "ai <prompt>"; Deps = "curl" }
        [pscustomobject]@{ Category = "ai"; Name = "gcommit-ai"; Description = "Generate a conventional commit message from staged diff"; Usage = "gcommit-ai"; Deps = "git" }
        [pscustomobject]@{ Category = "ai"; Name = "gai"; Description = "Shortcut for gcommit-ai"; Usage = "gai"; Deps = "git" }
        [pscustomobject]@{ Category = "ai"; Name = "ollamals"; Description = "List running Ollama models and VRAM usage"; Usage = "ollamals"; Deps = "" }
        [pscustomobject]@{ Category = "ai"; Name = "ollamastop"; Description = "Unload/stop a running Ollama model"; Usage = "ollamastop [model]"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "corscheck"; Description = "Check CORS response headers for a URL"; Usage = "corscheck <url> [origin]"; Deps = "curl" }
        [pscustomobject]@{ Category = "security"; Name = "jwtexpire"; Description = "Show human-readable time remaining for a JWT"; Usage = "jwtexpire <token>"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "webhook-dump"; Description = "Spin up a local HTTP listener to dump incoming webhooks"; Usage = "webhook-dump [port]"; Deps = "" }
        [pscustomobject]@{ Category = "net"; Name = "killdev"; Description = "Kill common dev server ports (3000, 3001, 5173, 8000, 8080)"; Usage = "killdev [extra-ports...]"; Deps = "" }
        [pscustomobject]@{ Category = "dev"; Name = "devclean"; Description = "Clean heavy dev caches (node_modules, pycache, docker, pkg)"; Usage = "devclean"; Deps = "" }
        [pscustomobject]@{ Category = "dev"; Name = "findreplace"; Description = "Safe find and replace across text files with preview"; Usage = "findreplace <find> <replace> [dir]"; Deps = "" }
        [pscustomobject]@{ Category = "prod"; Name = "slugify"; Description = "Convert text to a clean URL/branch slug"; Usage = "slugify <text>"; Deps = "" }
        [pscustomobject]@{ Category = "prod"; Name = "codestats"; Description = "Line count statistics grouped by file extension"; Usage = "codestats [dir]"; Deps = "" }
        [pscustomobject]@{ Category = "prod"; Name = "pathclean"; Description = "Deduplicate and clean non-existent directories from PATH"; Usage = "pathclean"; Deps = "" }
        [pscustomobject]@{ Category = "git"; Name = "gtag"; Description = "Create an annotated git tag and push to origin"; Usage = "gtag <tag> [message]"; Deps = "git" }
        [pscustomobject]@{ Category = "net"; Name = "syncdir"; Description = "Sync directories with rsync -avz --progress"; Usage = "syncdir <src> <dest>"; Deps = "rsync" }
        [pscustomobject]@{ Category = "net"; Name = "scpup"; Description = "Copy a file or directory to a remote host via scp"; Usage = "scpup <local-path> <user@host:remote-path>"; Deps = "scp" }
        [pscustomobject]@{ Category = "system"; Name = "svcstatus"; Description = "Check status of a system service"; Usage = "svcstatus <service>"; Deps = "" }
        [pscustomobject]@{ Category = "system"; Name = "svcrestart"; Description = "Restart a system service"; Usage = "svcrestart <service>"; Deps = "" }
        [pscustomobject]@{ Category = "system"; Name = "jlogs"; Description = "Follow logs for a system service"; Usage = "jlogs <service>"; Deps = "" }
        [pscustomobject]@{ Category = "gitlab"; Name = "gl-pipelines"; Description = "List recent GitLab CI pipelines for a project"; Usage = "gl-pipelines [project-id]"; Deps = "curl,jq" }
        [pscustomobject]@{ Category = "gitlab"; Name = "gl-trigger"; Description = "Trigger a GitLab CI pipeline on a branch/ref"; Usage = "gl-trigger <ref> [project-id]"; Deps = "curl" }
        [pscustomobject]@{ Category = "aws"; Name = "awswho"; Description = "Show current AWS caller identity and active profile"; Usage = "awswho"; Deps = "aws" }
        [pscustomobject]@{ Category = "aws"; Name = "awsprofile"; Description = "Switch or list AWS_PROFILE from ~/.aws/config"; Usage = "awsprofile [profile]"; Deps = "fzf" }
        [pscustomobject]@{ Category = "aws"; Name = "s3ls"; Description = "List S3 buckets or objects under an S3 path"; Usage = "s3ls [s3://bucket/prefix]"; Deps = "aws" }
        [pscustomobject]@{ Category = "aws"; Name = "s3sync"; Description = "Sync a local directory with an S3 bucket"; Usage = "s3sync <src> <dest>"; Deps = "aws" }
        [pscustomobject]@{ Category = "aws"; Name = "ec2ls"; Description = "List EC2 instances in a compact table"; Usage = "ec2ls"; Deps = "aws" }
        [pscustomobject]@{ Category = "aws"; Name = "ec2start"; Description = "Start EC2 instance(s) by ID or fzf picker"; Usage = "ec2start [instance-id...]"; Deps = "aws,fzf" }
        [pscustomobject]@{ Category = "aws"; Name = "ec2stop"; Description = "Stop EC2 instance(s) by ID or fzf picker"; Usage = "ec2stop [instance-id...]"; Deps = "aws,fzf" }
        [pscustomobject]@{ Category = "aws"; Name = "awslogs"; Description = "Follow CloudWatch logs for a log group"; Usage = "awslogs <log-group>"; Deps = "aws" }
        [pscustomobject]@{ Category = "terraform"; Name = "tfi"; Description = "Initialize a Terraform working directory"; Usage = "tfi [args...]"; Deps = "terraform" }
        [pscustomobject]@{ Category = "terraform"; Name = "tfp"; Description = "Preview Terraform execution plan"; Usage = "tfp [args...]"; Deps = "terraform" }
        [pscustomobject]@{ Category = "terraform"; Name = "tfa"; Description = "Apply Terraform changes"; Usage = "tfa [args...]"; Deps = "terraform" }
        [pscustomobject]@{ Category = "terraform"; Name = "tfd"; Description = "Destroy Terraform-managed infrastructure"; Usage = "tfd [args...]"; Deps = "terraform" }
        [pscustomobject]@{ Category = "terraform"; Name = "tffmt"; Description = "Recursively format and validate Terraform config"; Usage = "tffmt"; Deps = "terraform" }
        [pscustomobject]@{ Category = "terraform"; Name = "tfout"; Description = "Print Terraform output values"; Usage = "tfout [name]"; Deps = "terraform" }
        [pscustomobject]@{ Category = "terraform"; Name = "tfws"; Description = "Switch Terraform workspace (or fuzzy-pick with fzf)"; Usage = "tfws [workspace]"; Deps = "terraform,fzf" }
        [pscustomobject]@{ Category = "git"; Name = "gtoday"; Description = "Today commits with shortstat and net diff summary since midnight"; Usage = "gtoday"; Deps = "git" }
        [pscustomobject]@{ Category = "git"; Name = "ghchecks"; Description = "Check or watch GitHub Actions CI status for current branch"; Usage = "ghchecks [--watch]"; Deps = "gh" }
        [pscustomobject]@{ Category = "git"; Name = "ghpr"; Description = "Create a GitHub Pull Request for the current branch"; Usage = "ghpr [--fill]"; Deps = "gh" }
        [pscustomobject]@{ Category = "git"; Name = "ghissues"; Description = "Fuzzy-pick an open GitHub issue and create a branch"; Usage = "ghissues"; Deps = "gh,fzf" }
        [pscustomobject]@{ Category = "net"; Name = "cidr"; Description = "Subnet / CIDR calculator (network, broadcast, range, hosts)"; Usage = "cidr <ip/prefix>"; Deps = "python3" }
        [pscustomobject]@{ Category = "net"; Name = "dnsprop"; Description = "Compare DNS A records across 1.1.1.1, 8.8.8.8, and 9.9.9.9"; Usage = "dnsprop <domain>"; Deps = "dig" }
        [pscustomobject]@{ Category = "net"; Name = "sshtunnel"; Description = "Open a quick SSH local port-forward tunnel"; Usage = "sshtunnel <local-port> <user@host> <remote-port>"; Deps = "ssh" }
        [pscustomobject]@{ Category = "security"; Name = "sslgen"; Description = "Generate a self-signed TLS certificate and key for local dev"; Usage = "sslgen [domain]"; Deps = "openssl" }
        [pscustomobject]@{ Category = "security"; Name = "randhex"; Description = "Generate a random hex secret or API key"; Usage = "randhex [bytes]"; Deps = "" }
        [pscustomobject]@{ Category = "prod"; Name = "csvview"; Description = "Pretty-print a CSV file as an aligned terminal table"; Usage = "csvview <file.csv>"; Deps = "" }
        [pscustomobject]@{ Category = "prod"; Name = "json2yaml"; Description = "Convert a JSON file to YAML"; Usage = "json2yaml <file.json>"; Deps = "yq,python3" }
        [pscustomobject]@{ Category = "prod"; Name = "yaml2json"; Description = "Convert a YAML file to JSON"; Usage = "yaml2json <file.yaml>"; Deps = "yq,python3" }
    )
}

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

