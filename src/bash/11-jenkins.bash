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

