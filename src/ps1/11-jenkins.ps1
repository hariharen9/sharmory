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
