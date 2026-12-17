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
$script:SharmoryVersion = "{{SHARMORY_VERSION}}"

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

