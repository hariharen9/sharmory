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
