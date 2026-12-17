#########################################################################
# 12b. TERRAFORM
#########################################################################

# Initialize a Terraform working directory
# Usage: tfi [args...]
tfi() {
    _sharmory_need terraform || return 1
    terraform init "$@"
}

# Preview Terraform execution plan
# Usage: tfp [args...]
tfp() {
    _sharmory_need terraform || return 1
    terraform plan "$@"
}

# Apply Terraform changes
# Usage: tfa [args...]
tfa() {
    _sharmory_need terraform || return 1
    terraform apply "$@"
}

# Destroy Terraform-managed infrastructure
# Usage: tfd [args...]
tfd() {
    _sharmory_need terraform || return 1
    terraform destroy "$@"
}

# Recursively format and validate Terraform configuration
# Usage: tffmt
tffmt() {
    _sharmory_need terraform || return 1
    terraform fmt -recursive && terraform validate
}

# Print Terraform output values
# Usage: tfout [name]
tfout() {
    _sharmory_need terraform || return 1
    if [[ -n "$1" ]]; then
        terraform output "$1"
    else
        terraform output
    fi
}

# Switch Terraform workspace (or fuzzy-pick with fzf)
# Usage: tfws [workspace]
tfws() {
    _sharmory_need terraform || return 1
    local ws="$1"
    if [[ -z "$ws" ]]; then
        _sharmory_need fzf || { terraform workspace list; return 0; }
        ws=$(terraform workspace list | sed 's/^[* ]*//' | grep -v '^$' | fzf --prompt="tf-workspace> ")
    fi
    [[ -z "$ws" ]] && return 0
    terraform workspace select "$ws"
}
