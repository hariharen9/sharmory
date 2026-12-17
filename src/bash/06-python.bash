#########################################################################
# 6. PYTHON
#########################################################################

# Create and activate a Python virtual environment in ./venv
venvcreate() {
    python3 -m venv venv && source venv/bin/activate
    echo "Virtualenv created and activated. Run 'deactivate' to exit."
}

# Remove all __pycache__ dirs and .pyc files recursively
pyclean() {
    find . -type d -name '__pycache__' -exec rm -rf {} + 2>/dev/null
    find . -type f -name '*.pyc' -delete
    echo "Cleaned Python cache files."
}

# Freeze current environment's packages into requirements.txt
pyfreeze() {
    pip freeze > requirements.txt
    echo "Wrote $(wc -l < requirements.txt) packages to requirements.txt"
}

# Show the active Python and pip versions, and whether a venv is active
# Install packages from requirements.txt; does nothing if the file is missing
# Usage: pipinstall
pipinstall() {
    if [[ ! -f requirements.txt ]]; then
        echo "No requirements.txt found in the current directory."
        return 1
    fi
    pip install -r requirements.txt
}

pyversion() {
    printf "python : %s\n" "$(python3 --version 2>/dev/null || echo 'not found')"
    printf "pip    : %s\n" "$(pip3 --version 2>/dev/null || echo 'not found')"
    if [[ -n "$VIRTUAL_ENV" ]]; then
        printf "venv   : %s (active)\n" "$VIRTUAL_ENV"
    else
        printf "venv   : (none active)\n"
    fi
}

# Run ruff (preferred) or flake8/pyflakes for linting, then mypy for type-checking
# Falls back gracefully if tools are missing
# Usage: pycheck [path]
pycheck() {
    local target="${1:-.}"
    local found=0
    if command -v ruff &>/dev/null; then
        echo "==> ruff $target"
        ruff check "$target"
        found=1
    elif command -v flake8 &>/dev/null; then
        echo "==> flake8 $target"
        flake8 "$target"
        found=1
    elif command -v pyflakes &>/dev/null; then
        echo "==> pyflakes $target"
        pyflakes "$target"
        found=1
    fi
    if command -v mypy &>/dev/null; then
        echo "==> mypy $target"
        mypy "$target"
        found=1
    fi
    if [[ $found -eq 0 ]]; then
        echo "No linter found. Install ruff, flake8, or mypy."
        return 1
    fi
}

# Run pytest with verbose output; pass extra args to pytest
# Usage: pytest-run [args...]
pytest-run() {
    if command -v pytest &>/dev/null; then
        pytest -v "$@"
    elif [[ -x venv/bin/pytest ]]; then
        venv/bin/pytest -v "$@"
    elif [[ -x .venv/bin/pytest ]]; then
        .venv/bin/pytest -v "$@"
    else
        echo "pytest not found. Install it: pip install pytest"
        return 1
    fi
}

# Watch Python files and re-run pytest on change (requires entr or watchexec)
# Usage: pywatch [test-path]
pywatch() {
    local target="${1:-tests}"
    if command -v entr &>/dev/null; then
        find . -name '*.py' -not -path '*/.git*' -not -path '*/\.*' 2>/dev/null \
            | entr -c python3 -m pytest -v "$target"
    elif command -v watchexec &>/dev/null; then
        watchexec --exts py -- python3 -m pytest -v "$target"
    else
        echo "Install entr or watchexec to use pywatch."
        return 1
    fi
}

# Show all installed packages and their sizes, sorted largest first
# Usage: pydeps
pydeps() {
    pip list --format=columns 2>/dev/null || pip list
}

# Upgrade all packages listed in requirements.txt to their latest versions
# Usage: pyupgrade
pyupgrade() {
    if [[ ! -f requirements.txt ]]; then
        echo "No requirements.txt found."
        return 1
    fi
    pip install --upgrade -r requirements.txt
}

# Diff the current pip freeze output against the committed requirements.txt
# Usage: pyrequirements-diff
pyrequirements-diff() {
    if [[ ! -f requirements.txt ]]; then
        echo "No requirements.txt found."
        return 1
    fi
    diff <(sort requirements.txt) <(pip freeze 2>/dev/null | sort)
}

# Run a Python script using the venv interpreter if one is active or present
# Usage: pyrun <script.py> [args...]
pyrun() {
    if [[ -z "$1" ]]; then
        echo "Usage: pyrun <script.py> [args...]"
        return 1
    fi
    local py="python3"
    if [[ -n "$VIRTUAL_ENV" ]]; then
        py="$VIRTUAL_ENV/bin/python"
    elif [[ -x venv/bin/python ]]; then
        py="venv/bin/python"
    elif [[ -x .venv/bin/python ]]; then
        py=".venv/bin/python"
    fi
    "$py" "$@"
}

# Profile a Python script with cProfile and print the top 20 hotspots
# Usage: pyprofile <script.py> [args...]
pyprofile() {
    if [[ -z "$1" ]]; then
        echo "Usage: pyprofile <script.py> [args...]"
        return 1
    fi
    python3 -m cProfile -s cumulative "$@" | head -30
}

# Create a .venv virtual environment (PEP 668 / modern convention) and activate it
# Prefers uv if available for speed
# Usage: pyvenv
pyvenv() {
    if command -v uv &>/dev/null; then
        uv venv .venv
    else
        python3 -m venv .venv
    fi
    source .venv/bin/activate
    echo "Virtual environment .venv activated. Run 'deactivate' to exit."
}

