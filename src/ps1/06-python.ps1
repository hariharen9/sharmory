#########################################################################
# 6. PYTHON
#########################################################################

# Create and activate a Python virtual environment in .\venv
function venvcreate {
    python -m venv venv
    . .\venv\Scripts\Activate.ps1
    Write-Host "Virtualenv created and activated. Run 'deactivate' to exit."
}

# Remove all __pycache__ dirs and .pyc files recursively
function pyclean {
    Get-ChildItem -Recurse -Directory -Filter "__pycache__" -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force
    Get-ChildItem -Recurse -File -Filter "*.pyc" -ErrorAction SilentlyContinue | Remove-Item -Force
    Write-Host "Cleaned Python cache files."
}

# Freeze current environment's packages into requirements.txt
function pyfreeze {
    pip freeze | Out-File -Encoding utf8 requirements.txt
    $count = (Get-Content requirements.txt | Measure-Object -Line).Lines
    Write-Host "Wrote $count packages to requirements.txt"
}

# Show the active Python and pip versions, and whether a venv is active
# Install packages from requirements.txt; does nothing if the file is missing
# Usage: pipinstall
function pipinstall {
    if (-not (Test-Path requirements.txt)) {
        Write-Host "No requirements.txt found in the current directory."
        return
    }
    pip install -r requirements.txt
}

function pyversion {
    $pv  = if (Get-Command python  -EA SilentlyContinue) { python  --version } else { "not found" }
    $pip = if (Get-Command pip     -EA SilentlyContinue) { pip     --version } else { "not found" }
    Write-Host "python : $pv"
    Write-Host "pip    : $pip"
    if ($env:VIRTUAL_ENV) { Write-Host "venv   : $env:VIRTUAL_ENV (active)" }
    else                   { Write-Host "venv   : (none active)" }
}

# Run ruff (preferred) or flake8 for linting, then mypy for type-checking
# Usage: pycheck [path]
function pycheck {
    param([string]$Target = ".")
    $found = $false
    if (Get-Command ruff -EA SilentlyContinue) {
        Write-Host "==> ruff $Target"
        ruff check $Target
        $found = $true
    } elseif (Get-Command flake8 -EA SilentlyContinue) {
        Write-Host "==> flake8 $Target"
        flake8 $Target
        $found = $true
    } elseif (Get-Command pyflakes -EA SilentlyContinue) {
        Write-Host "==> pyflakes $Target"
        pyflakes $Target
        $found = $true
    }
    if (Get-Command mypy -EA SilentlyContinue) {
        Write-Host "==> mypy $Target"
        mypy $Target
        $found = $true
    }
    if (-not $found) { Write-Host "No linter found. Install ruff, flake8, or mypy." }
}

# Run pytest with verbose output
# Usage: pytest-run [args...]
function pytest-run {
    $pt = $null
    if (Get-Command pytest -EA SilentlyContinue) { $pt = "pytest" }
    elseif (Test-Path "venv\Scripts\pytest.exe")  { $pt = "venv\Scripts\pytest.exe" }
    elseif (Test-Path ".venv\Scripts\pytest.exe") { $pt = ".venv\Scripts\pytest.exe" }
    if (-not $pt) { Write-Host "pytest not found. Run: pip install pytest"; return }
    & $pt -v @args
}

# Watch Python files and re-run pytest on change (requires watchexec)
# Usage: pywatch [test-path]
function pywatch {
    param([string]$TestPath = "tests")
    if (Get-Command watchexec -EA SilentlyContinue) {
        watchexec --exts py -- python -m pytest -v $TestPath
    } else {
        Write-Host "[!] Install watchexec to use pywatch."
        Write-Host "    winget install watchexec.watchexec  or  scoop install watchexec"
    }
}

# Show all installed pip packages
function pydeps {
    pip list
}

# Upgrade all packages listed in requirements.txt
function pyupgrade {
    if (-not (Test-Path requirements.txt)) { Write-Host "No requirements.txt found."; return }
    pip install --upgrade -r requirements.txt
}

# Diff the current pip freeze output against requirements.txt
function pyrequirements-diff {
    if (-not (Test-Path requirements.txt)) { Write-Host "No requirements.txt found."; return }
    $frozen  = (pip freeze 2>$null) | Sort-Object
    $current = (Get-Content requirements.txt) | Sort-Object
    $diff = Compare-Object $current $frozen
    if (-not $diff) { Write-Host "No differences found." }
    else {
        $diff | ForEach-Object {
            $sign = if ($_.SideIndicator -eq "=>") { "+" } else { "-" }
            Write-Host "  $sign $($_.InputObject)"
        }
    }
}

# Run a Python script using the venv interpreter if one is present
# Usage: pyrun <script.py> [args...]
function pyrun {
    param([Parameter(Mandatory)][string]$Script)
    $py = "python"
    if ($env:VIRTUAL_ENV) { $py = Join-Path $env:VIRTUAL_ENV "Scripts\python.exe" }
    elseif (Test-Path "venv\Scripts\python.exe")  { $py = "venv\Scripts\python.exe" }
    elseif (Test-Path ".venv\Scripts\python.exe") { $py = ".venv\Scripts\python.exe" }
    & $py $Script @args
}

# Profile a Python script with cProfile and print the top hotspots
# Usage: pyprofile <script.py> [args...]
function pyprofile {
    param([Parameter(Mandatory)][string]$Script)
    python -m cProfile -s cumulative $Script @args | Select-Object -First 30
}

# Create a .venv virtual environment and activate it
# Prefers uv if available
function pyvenv {
    if (Get-Command uv -EA SilentlyContinue) {
        uv venv .venv
    } else {
        python -m venv .venv
    }
    . .venv\Scripts\Activate.ps1
    Write-Host "Virtual environment .venv activated. Run 'deactivate' to exit."
}

