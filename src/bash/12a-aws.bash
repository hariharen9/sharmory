#########################################################################
# 12a. AWS CLI
#########################################################################

# Show current AWS caller identity and active profile
# Usage: awswho
awswho() {
    _sharmory_need aws || return 1
    echo "Profile: ${AWS_PROFILE:-default}"
    aws sts get-caller-identity
}

# Switch or list AWS_PROFILE from ~/.aws/config and ~/.aws/credentials
# Usage: awsprofile [profile]
awsprofile() {
    local profile="$1"
    if [[ -z "$profile" ]]; then
        local profiles=""
        if [[ -f "$HOME/.aws/config" ]]; then
            profiles=$(grep -E '^\[(profile )?' "$HOME/.aws/config" | sed -E 's/^\[(profile )?([^]]+)\]/\2/')
        fi
        if [[ -f "$HOME/.aws/credentials" ]]; then
            profiles="${profiles}"$'\n'"$(grep -E '^\[' "$HOME/.aws/credentials" | tr -d '[]')"
        fi
        profiles=$(printf '%s\n' "$profiles" | awk 'NF && !seen[$0]++')
        if [[ -z "$profiles" ]]; then
            echo "No AWS profiles found in ~/.aws/config or ~/.aws/credentials."
            return 1
        fi
        if command -v fzf &>/dev/null; then
            profile=$(printf '%s\n' "$profiles" | fzf --prompt="aws-profile> ")
        else
            printf '%s\n' "$profiles"
            return 0
        fi
    fi
    [[ -z "$profile" ]] && return 0
    export AWS_PROFILE="$profile"
    echo "AWS_PROFILE=$AWS_PROFILE"
}

# List S3 buckets or objects under an S3 path
# Usage: s3ls [s3://bucket/prefix]
s3ls() {
    _sharmory_need aws || return 1
    if [[ -z "$1" ]]; then
        aws s3 ls
    else
        aws s3 ls "$1"
    fi
}

# Sync a local directory with an S3 bucket
# Usage: s3sync <src> <dest>
s3sync() {
    if [[ -z "$1" || -z "$2" ]]; then
        echo "Usage: s3sync <src> <dest>"
        return 1
    fi
    _sharmory_need aws || return 1
    aws s3 sync "$1" "$2"
}

# List EC2 instances in a compact table
# Usage: ec2ls
ec2ls() {
    _sharmory_need aws || return 1
    aws ec2 describe-instances \
        --query 'Reservations[].Instances[].[InstanceId,State.Name,InstanceType,PrivateIpAddress,PublicIpAddress,Tags[?Key==`Name`]|[0].Value]' \
        --output table
}

# Start EC2 instance(s) by ID or interactive fzf picker
# Usage: ec2start [instance-id...]
ec2start() {
    _sharmory_need aws || return 1
    local ids=("$@")
    if (( ${#ids[@]} == 0 )); then
        _sharmory_need fzf || { echo "Usage: ec2start <instance-id...>"; return 1; }
        local picked
        picked=$(aws ec2 describe-instances --filters "Name=instance-state-name,Values=stopped" \
            --query 'Reservations[].Instances[].[InstanceId,Tags[?Key==`Name`]|[0].Value]' \
            --output text | fzf --multi --prompt="start-ec2> " | awk '{print $1}')
        [[ -z "$picked" ]] && return 0
        mapfile -t ids <<< "$picked"
    fi
    aws ec2 start-instances --instance-ids "${ids[@]}"
}

# Stop EC2 instance(s) by ID or interactive fzf picker
# Usage: ec2stop [instance-id...]
ec2stop() {
    _sharmory_need aws || return 1
    local ids=("$@")
    if (( ${#ids[@]} == 0 )); then
        _sharmory_need fzf || { echo "Usage: ec2stop <instance-id...>"; return 1; }
        local picked
        picked=$(aws ec2 describe-instances --filters "Name=instance-state-name,Values=running" \
            --query 'Reservations[].Instances[].[InstanceId,Tags[?Key==`Name`]|[0].Value]' \
            --output text | fzf --multi --prompt="stop-ec2> " | awk '{print $1}')
        [[ -z "$picked" ]] && return 0
        mapfile -t ids <<< "$picked"
    fi
    aws ec2 stop-instances --instance-ids "${ids[@]}"
}

# Follow CloudWatch logs for a log group
# Usage: awslogs <log-group>
awslogs() {
    if [[ -z "$1" ]]; then
        echo "Usage: awslogs <log-group>"
        return 1
    fi
    _sharmory_need aws || return 1
    aws logs tail "$1" --follow
}
