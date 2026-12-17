#########################################################################
# 11. CI / JENKINS
# (requires JENKINS_URL, JENKINS_USER, JENKINS_TOKEN env vars to be set)
#########################################################################

# Get a CSRF crumb from Jenkins (needed for authenticated POST requests)
jenk-crumb() {
    _sharmory_need jq || return 1
    curl -s -u "$JENKINS_USER:$JENKINS_TOKEN" \
        "$JENKINS_URL/crumbIssuer/api/json" | jq -r '.crumb'
}

# Trigger a build for the given Jenkins job name
# Usage: jenk-build <job-name>
jenk-build() {
    if [ -z "$1" ]; then
        echo "Usage: jenk-build <job-name>"
        return 1
    fi
    local crumb
    crumb=$(jenk-crumb)
    curl -s -X POST \
        -u "$JENKINS_USER:$JENKINS_TOKEN" \
        -H "Jenkins-Crumb: $crumb" \
        "$JENKINS_URL/job/$1/build"
}

# Fetch the console log of the last build for a Jenkins job
# Usage: jenk-logs <job-name>
jenk-logs() {
    if [ -z "$1" ]; then
        echo "Usage: jenk-logs <job-name>"
        return 1
    fi
    curl -s -u "$JENKINS_USER:$JENKINS_TOKEN" \
        "$JENKINS_URL/job/$1/lastBuild/consoleText"
}

# List all job names available on the configured Jenkins server
jenk-jobs() {
    _sharmory_need jq || return 1
    curl -s -u "$JENKINS_USER:$JENKINS_TOKEN" \
        "$JENKINS_URL/api/json" | jq -r '.jobs[].name'
}


# List recent GitLab CI pipelines for a project
# Requires GITLAB_TOKEN (and GITLAB_PROJECT_ID or pass [project-id])
# Usage: gl-pipelines [project-id]
gl-pipelines() {
    local pid="${1:-$GITLAB_PROJECT_ID}"
    local base="${GITLAB_URL:-https://gitlab.com}"
    if [[ -z "$GITLAB_TOKEN" || -z "$pid" ]]; then
        echo "Usage: gl-pipelines [project-id]  (requires GITLAB_TOKEN and GITLAB_PROJECT_ID)"
        return 1
    fi
    _sharmory_need jq || return 1
    curl -fsSL -H "PRIVATE-TOKEN: $GITLAB_TOKEN" \
        "${base}/api/v4/projects/${pid}/pipelines?per_page=10" | \
        jq -r '.[] | "\(.id)\t\(.status)\t\(.ref)\t\(.web_url)"'
}

# Trigger a GitLab CI pipeline on a branch/ref
# Requires GITLAB_TOKEN (and GITLAB_PROJECT_ID or pass [project-id])
# Usage: gl-trigger <ref> [project-id]
gl-trigger() {
    local ref="$1"
    local pid="${2:-$GITLAB_PROJECT_ID}"
    local base="${GITLAB_URL:-https://gitlab.com}"
    if [[ -z "$ref" || -z "$GITLAB_TOKEN" || -z "$pid" ]]; then
        echo "Usage: gl-trigger <ref> [project-id]  (requires GITLAB_TOKEN and GITLAB_PROJECT_ID)"
        return 1
    fi
    curl -fsSL -X POST -H "PRIVATE-TOKEN: $GITLAB_TOKEN" \
        "${base}/api/v4/projects/${pid}/pipeline?ref=${ref}"
}
