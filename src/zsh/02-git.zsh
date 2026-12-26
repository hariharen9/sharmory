#########################################################################
# 2. GIT
#########################################################################

# Undo the last git commit but keep the changes staged
gitundo() {
    git reset --soft HEAD~1
    echo "Last commit undone. Changes are staged."
    git status --short
}

# Find local branches already merged into main/master and offer to delete them
branchclean() {
    local merged base
    base=$(git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's@^refs/remotes/origin/@@')
    base=${base:-main}
    merged=$(git branch --merged "$base" 2>/dev/null | grep -v -E "(^\*|$base|master)" | tr -d ' ')
    if [ -z "$merged" ]; then
        echo "Nothing to clean."
        return 0
    fi
    echo "Merged branches to delete:"
    echo "$merged"
    read "confirm?Delete these? (y/N) "
    [[ "$confirm" == "y" ]] && echo "$merged" | xargs -n 1 git branch -d
}

# List local git branches sorted by last commit date (most recent activity first)
branchage() {
    git for-each-ref --sort=-committerdate refs/heads/ \
        --format='%(committerdate:relative)%09%(refname:short)' | \
        awk -F'\t' '{printf "%-20s %s\n", $1, $2}'
}

# Show today's commits authored by you (since midnight)
gitlog-today() {
    git log --since=midnight --oneline --author="$(git config user.name)"
}

# Git add + commit + push in one step, with a confirmation prompt if on main/master
# Usage: gacp <commit message>
gacp() {
    if [ -z "$1" ]; then
        echo "Usage: gacp <commit message>"
        return 1
    fi
    local branch
    branch=$(git branch --show-current)
    if [[ "$branch" == "main" || "$branch" == "master" ]]; then
        read "confirm?⚠️  You're on '$branch'. Push directly? (y/N) "
        [[ "$confirm" != "y" ]] && echo "Aborted." && return 1
    fi
    git add -A && git commit -m "$1" && git push origin "$branch"
}

# Clone a repo and cd straight into it
# Usage: gclone <repo-url> [dir]
gclone() {
    if [ -z "$1" ]; then
        echo "Usage: gclone <repo-url> [dir]"
        return 1
    fi
    local dest
    dest="${2:-$(basename "${1%.git}")}"
    git clone "$1" "$dest" || return 1
    if [[ -d "$dest" ]]; then
        cd "$dest"
    else
        echo "Warning: expected directory '$dest' not found after clone."
        return 1
    fi
}

# Commit "work in progress" — quick checkpoint commit for uncommitted changes
gwip() {
    git add -A && git commit -m "WIP: $(date +%Y-%m-%d\ %H:%M)"
}

# Undo the last WIP commit created by gwip (soft reset, keeps changes staged)
gunwip() {
    local msg
    msg=$(git log -1 --pretty=%B)
    if [[ "$msg" == WIP:* ]]; then
        git reset --soft HEAD~1
        echo "WIP commit undone."
    else
        echo "Last commit isn't a WIP commit, aborting."
    fi
}

# Delete local remote-tracking branches whose remote counterpart is gone
gitprune() {
    git fetch --prune
    git branch -vv | awk '/: gone]/{print $1}' | xargs -r -n 1 git branch -d
}

# Interactively pick a branch to switch to via fzf, including remotes
gswitch() {
    _sharmory_need fzf || return 1
    local branch
    branch=$(git branch -a --format='%(refname:short)' | grep -v HEAD | sort -u | fzf --prompt="branch> ")
    [ -z "$branch" ] && return 0
    git switch "${branch#origin/}" 2>/dev/null || git switch -c "${branch#origin/}" "$branch"
}

# Diff the current branch against main/master (or a given base)
# Usage: prdiff [base-branch]
prdiff() {
    local base=${1:-main}
    git diff "$base"...HEAD
}

# Show contributor commit counts for the current repo, sorted by count
gitcontributors() {
    git log --format='%aN' | sort | uniq -c | sort -rn
}

# Show total size of the .git directory
gitsize() {
    du -sh .git 2>/dev/null
}

# List files with unresolved merge conflicts
gitconflicts() {
    git diff --name-only --diff-filter=U
}

# Fetch a .gitignore template from gitignore.io and append it to .gitignore
# Usage: gitignore <lang1,lang2,...>  e.g. gitignore go,node,macos
gitignore() {
    if [ -z "$1" ]; then
        echo "Usage: gitignore <lang1,lang2,...>  e.g. gitignore go,node,macos"
        return 1
    fi
    curl -sL "https://www.toptal.com/developers/gitignore/api/$1" >> .gitignore
    echo "Appended $1 templates to .gitignore"
}

# Interactive git stash picker — pop, apply, or drop a stash entry via fzf
gstash() {
    _sharmory_need fzf || return 1
    local entry action
    entry=$(git stash list | fzf --prompt="stash> " --preview='git stash show -p {1}')
    [[ -z "$entry" ]] && return 0
    local stash_ref
    stash_ref=$(echo "$entry" | cut -d: -f1)
    echo "Action for $stash_ref — (p)op  (a)pply  (d)rop  [p/a/d]:"
    read -r action
    case "$action" in
        p) git stash pop "$stash_ref"   ;;
        a) git stash apply "$stash_ref" ;;
        d) git stash drop "$stash_ref"  ;;
        *) echo "Aborted." ;;
    esac
}

# Interactive rebase — pick how many commits to rebase interactively
# Usage: grebase [n]   (omit n to pick via prompt)
grebase() {
    local n=$1
    if [[ -z "$n" ]]; then
        echo "How many commits back do you want to rebase?"
        read -r n
    fi
    if ! [[ "$n" =~ ^[0-9]+$ ]]; then
        echo "Expected a positive integer, got: $n"
        return 1
    fi
    git rebase -i "HEAD~$n"
}

# Open the current repo's GitHub/GitLab/Bitbucket URL in the browser
gopen() {
    local remote
    remote=$(git remote get-url origin 2>/dev/null)
    if [[ -z "$remote" ]]; then
        echo "No 'origin' remote found."
        return 1
    fi
    # Normalise SSH → HTTPS: git@github.com:user/repo.git → https://github.com/user/repo
    local url
    if [[ "$remote" == git@* ]]; then
        url=$(echo "$remote" | sed -E 's|git@([^:]+):(.+)(\.git)?$|https://\1/\2|')
    else
        url="${remote%.git}"
    fi
    echo "Opening: $url"
    if command -v open &>/dev/null; then
        open "$url"
    elif command -v xdg-open &>/dev/null; then
        xdg-open "$url"
    else
        echo "$url"
    fi
}

# Open a PR creation page for the current branch on GitHub/GitLab/Bitbucket
gpr() {
    local remote branch url base
    remote=$(git remote get-url origin 2>/dev/null)
    if [[ -z "$remote" ]]; then
        echo "No 'origin' remote found."
        return 1
    fi
    branch=$(git branch --show-current 2>/dev/null)
    if [[ -z "$branch" ]]; then
        echo "Not on a branch."
        return 1
    fi
    # Normalise SSH → HTTPS
    if [[ "$remote" == git@* ]]; then
        base=$(echo "$remote" | sed -E 's|git@([^:]+):(.+)(\.git)?$|https://\1/\2|')
    else
        base="${remote%.git}"
    fi
    # Build the compare URL per host
    case "$base" in
        *github.com*)  url="${base}/compare/${branch}?expand=1" ;;
        *gitlab.com*)  url="${base}/-/merge_requests/new?merge_request[source_branch]=${branch}" ;;
        *bitbucket.org*) url="${base}/pull-requests/new?source=${branch}" ;;
        *)             url="${base}/compare/${branch}" ;;
    esac
    echo "Opening PR page: $url"
    if command -v open &>/dev/null; then
        open "$url"
    elif command -v xdg-open &>/dev/null; then
        xdg-open "$url"
    else
        echo "$url"
    fi
}

# Rename a git branch locally and on the remote, updating tracking refs
# Usage: gitbranch-rename <old-name> <new-name>
gitbranch-rename() {
    if [[ -z "$1" || -z "$2" ]]; then
        echo "Usage: gitbranch-rename <old-name> <new-name>"
        return 1
    fi
    local old=$1 new=$2
    git branch -m "$old" "$new"
    git push origin --delete "$old" 2>/dev/null && echo "Deleted remote '$old'"
    git push origin -u "$new"
    echo "Renamed '$old' → '$new' locally and on remote."
}

# Pretty one-line graph log for the whole repo
gitlog-graph() {
    git log --graph --oneline --decorate --all --color "$@"
}

# Combined cleanup: prune remote-tracking refs, delete merged branches, tidy Go module
gcleanup() {
    echo "==> gitprune"
    gitprune
    echo "==> branchclean"
    branchclean
    if [[ -f go.mod ]]; then
        echo "==> goclean"
        goclean
    fi
    echo "Done."
}

# Show the N most recently checked-out branches from the reflog
# Usage: grecentbranch [n]
grecentbranch() {
    local n=${1:-10}
    git reflog --format='%gs' 2>/dev/null \
        | grep -oP '(?<=checkout: moving from ).*(?= to )' \
        | awk '!seen[$0]++' \
        | head -n "$n"
}

# Amend the last commit message without touching the stage
# Usage: gcamend <new message>
gcamend() {
    if [[ -z "$1" ]]; then
        echo "Usage: gcamend <new message>"
        return 1
    fi
    git commit --amend --allow-empty -m "$*"
}

# Show what is currently staged (ready to commit)
gdiffstage() {
    git diff --cached
}

# Open the last open pull request for the current branch on GitHub
# Falls back to listing all open PRs if gh CLI is available, else opens the compare URL
# Usage: greview
greview() {
    _sharmory_need gh || {
        # gh not installed — fall back to opening the PR list in browser
        gpr
        return $?
    }
    local branch
    branch=$(git branch --show-current 2>/dev/null)
    if [[ -z "$branch" ]]; then
        echo "Not on a branch."
        return 1
    fi
    local pr_url
    pr_url=$(gh pr view "$branch" --json url -q .url 2>/dev/null)
    if [[ -n "$pr_url" ]]; then
        echo "Opening PR: $pr_url"
        if command -v open &>/dev/null; then
            open "$pr_url"
        elif command -v xdg-open &>/dev/null; then
            xdg-open "$pr_url"
        else
            echo "$pr_url"
        fi
    else
        echo "No open PR found for branch '$branch'. Opening compare URL..."
        gpr
    fi
}

# Show per-author commit counts and lines added/deleted for the current repo
# Usage: gstats [--since <date>]
gstats() {
    local since_arg=()
    if [[ "$1" == "--since" && -n "$2" ]]; then
        since_arg=(--since="$2")
    fi
    echo "Commit counts by author:"
    git log "${since_arg[@]}" --format='%aN' | sort | uniq -c | sort -rn | \
        awk '{printf "  %5d  %s\n", $1, substr($0, index($0,$2))}'
    echo ""
    echo "Lines added / deleted by author:"
    git log "${since_arg[@]}" --numstat --format='%aN' | \
        awk '
            /^[^0-9]/ { author=$0; next }
            /^[0-9]/ {
                added[author]   += $1
                deleted[author] += $2
            }
            END {
                for (a in added)
                    printf "  %-30s  +%-8d  -%d\n", a, added[a], deleted[a]
            }
        ' | sort -t'+' -k2 -rn
}

# Archive the current git repo (HEAD) into an archive file
# Extension determines format: .zip (default), .tar, .tar.gz / .tgz, .tar.bz2
# Usage: gitarchive <name[.ext]>
gitarchive() {
    if [[ -z "$1" ]]; then
        echo "Usage: gitarchive <name[.ext]>"
        echo "  Supported: .zip (default), .tar, .tar.gz, .tgz, .tar.bz2"
        return 1
    fi
    if ! git rev-parse --git-dir &>/dev/null; then
        echo "Not inside a git repository."
        return 1
    fi
    local out="$1"
    # Infer format from extension; default to zip if none given
    case "$out" in
        *.tar.bz2)
            git archive --format=tar HEAD | bzip2 > "$out" ;;
        *.tar.gz|*.tgz)
            git archive --format=tar.gz HEAD -o "$out" ;;
        *.tar)
            git archive --format=tar HEAD -o "$out" ;;
        *.zip)
            git archive --format=zip HEAD -o "$out" ;;
        *)
            out="${out}.zip"
            git archive --format=zip HEAD -o "$out" ;;
    esac
    echo "Created: $out"
}


# Create an annotated git tag and push it to origin
# Usage: gtag <tag> [message]
gtag() {
    if [[ -z "$1" ]]; then
        echo "Usage: gtag <tag> [message]"
        return 1
    fi
    local tag="$1"
    local msg="${2:-Release $tag}"
    git tag -a "$tag" -m "$msg" && git push origin "$tag"
}

# Show today's commits with shortstat and net diff summary since midnight
# Usage: gtoday
gtoday() {
    if ! git rev-parse --is-inside-work-tree &>/dev/null; then
        echo "Not inside a git repository."
        return 1
    fi
    git log --since="midnight" --shortstat --oneline
    echo "---"
    if git rev-parse --verify -q "@{midnight}" &>/dev/null; then
        git diff --shortstat "@{midnight}" HEAD
    else
        local base
        base=$(git rev-list -n 1 --before="midnight" HEAD 2>/dev/null)
        if [[ -n "$base" ]]; then
            git diff --shortstat "$base" HEAD
        else
            echo "No baseline commit before midnight."
        fi
    fi
}

# Check or watch GitHub Actions CI status for the current branch
# Usage: ghchecks [--watch]
ghchecks() {
    _sharmory_need gh || return 1
    local branch
    branch=$(git branch --show-current 2>/dev/null)
    if [[ "$1" == "-w" || "$1" == "--watch" ]]; then
        gh run watch
    elif [[ -n "$branch" ]]; then
        gh run list --branch "$branch" --limit 5
    else
        gh run list --limit 5
    fi
}

# Create a GitHub Pull Request for the current branch
# Usage: ghpr [--fill]
ghpr() {
    _sharmory_need gh || return 1
    gh pr create "$@"
}

# Fuzzy-pick an open GitHub issue and create a branch for it
# Usage: ghissues
ghissues() {
    _sharmory_need gh || return 1
    _sharmory_need fzf || return 1
    local picked num title slug
    picked=$(gh issue list --limit 30 | fzf --prompt="issue> ")
    [[ -z "$picked" ]] && return 0
    num=$(printf '%s' "$picked" | awk '{print $1}' | tr -d '#')
    title=$(printf '%s' "$picked" | cut -f2- | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+|-+$//g' | cut -c1-40)
    slug="issue-${num}${title:+-$title}"
    git checkout -b "$slug"
}
