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
