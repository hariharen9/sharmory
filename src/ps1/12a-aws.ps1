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
