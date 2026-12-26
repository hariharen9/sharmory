#########################################################################
# 8. SECURITY & ENCODING
#########################################################################

# Generate a random base64 password (default 24 bytes)
# Usage: passgen [bytes]
function passgen {
    param([int]$Bytes = 24)
    $rand = New-Object byte[] $Bytes
    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($rand)
    [Convert]::ToBase64String($rand)
}

# Print the contents of your SSH public key(s)
function pubkey {
    Get-ChildItem "$HOME\.ssh\*.pub" -ErrorAction SilentlyContinue | ForEach-Object { Get-Content $_ }
}

# Generate a new ed25519 SSH keypair (requires OpenSSH client, ships with modern Windows)
# Usage: genssh <key-name> [email]
function genssh {
    param([Parameter(Mandatory)][string]$Name, [string]$Email = $Name)
    ssh-keygen -t ed25519 -f "$HOME\.ssh\$Name" -C $Email
}

# Base64 encode/decode text
function b64e {
    param([Parameter(Mandatory)][string]$Text)
    [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($Text))
}
function b64d {
    param([Parameter(Mandatory)][string]$Text)
    [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Text))
}

# URL-encode / URL-decode text
function urlencode {
    param([Parameter(Mandatory)][string]$Text)
    [System.Uri]::EscapeDataString($Text)
}
function urldecode {
    param([Parameter(Mandatory)][string]$Text)
    [System.Uri]::UnescapeDataString($Text)
}

# Compute MD5, SHA1, and SHA256 hashes of a file
# Usage: hashfile <file>
function hashfile {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path $Path)) {
        Write-Host "File not found: $Path"
        return
    }
    Write-Host "MD5:    $((Get-FileHash $Path -Algorithm MD5).Hash)"
    Write-Host "SHA1:   $((Get-FileHash $Path -Algorithm SHA1).Hash)"
    Write-Host "SHA256: $((Get-FileHash $Path -Algorithm SHA256).Hash)"
}

# Generate a random UUID v4
function genuuid {
    [guid]::NewGuid().ToString()
}

# Decode a JWT header and payload (no signature verification)
# Usage: jwtdecode <token>
function jwtdecode {
    param([Parameter(Mandatory)][string]$Token)
    $parts = $Token.Split(".")
    if ($parts.Count -lt 2) {
        Write-Host "Not a JWT."
        return
    }
    function ConvertFrom-SharmoryJwtPart([string]$Part) {
        $s = $Part.Replace("-", "+").Replace("_", "/")
        switch ($s.Length % 4) {
            2 { $s += "==" }
            3 { $s += "=" }
        }
        [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($s))
    }
    Write-Host "=== Header ==="
    $header = ConvertFrom-SharmoryJwtPart $parts[0]
    $payload = ConvertFrom-SharmoryJwtPart $parts[1]
    try { $header | ConvertFrom-Json | ConvertTo-Json -Depth 10 } catch { $header }
    Write-Host "=== Payload ==="
    try { $payload | ConvertFrom-Json | ConvertTo-Json -Depth 10 } catch { $payload }
}

# Lint a .env file for empty values, dupes, unquoted spaces, and plaintext secrets
# Usage: dotenv-check [file]
function dotenv-check {
    param([string]$Path = ".env")
    if (-not (Test-Path $Path)) {
        Write-Host "No such file: $Path"
        return
    }
    $issues = 0
    $seen = @{}
    $lineno = 0
    $script:DotenvIssues = 0
    Get-Content $Path | ForEach-Object {
        $lineno++
        $line = $_
        if ($line -match '^\s*$' -or $line -match '^\s*#') { return }
        if ($line -notmatch '^[A-Za-z_][A-Za-z0-9_]*=') {
            Write-Host ("  [WARN] line {0}: not a valid KEY=value pair: {1}" -f $lineno, $line)
            $script:DotenvIssues++
            return
        }
        $key = $line.Substring(0, $line.IndexOf("="))
        $value = $line.Substring($line.IndexOf("=") + 1)
        if ($seen.ContainsKey($key)) {
            Write-Host ("  [DUPE] line {0}: duplicate key '{1}'" -f $lineno, $key)
            $script:DotenvIssues++
        }
        $seen[$key] = $true
        if ([string]::IsNullOrEmpty($value)) {
            Write-Host ("  [EMPTY] line {0}: '{1}' has no value" -f $lineno, $key)
            $script:DotenvIssues++
            return
        }
        $quoted = ($value.StartsWith('"') -and $value.EndsWith('"')) -or ($value.StartsWith("'") -and $value.EndsWith("'"))
        if (-not $quoted -and $value -match '\s') {
            Write-Host ("  [QUOTE] line {0}: '{1}' value contains spaces but is not quoted" -f $lineno, $key)
            $script:DotenvIssues++
        }
        if ($key -match 'SECRET|PASSWORD|PASSWD|TOKEN|API_KEY|APIKEY|PRIVATE_KEY|AUTH') {
            if (-not $quoted -and $value -notmatch '^\$\{') {
                Write-Host ("  [SECRET] line {0}: '{1}' looks like a secret - consider quoting or using a vault" -f $lineno, $key)
                $script:DotenvIssues++
            }
        }
    }
    $issues = $script:DotenvIssues
    $script:DotenvIssues = 0
    if (-not $issues) {
        Write-Host "  $Path looks clean (no issues found)."
    } else {
        Write-Host ("  {0} issue(s) found in {1}" -f $issues, $Path)
    }
}


# Generate a self-signed TLS certificate and private key for local dev
# Usage: sslgen [domain]   defaults to localhost
function sslgen {
    param([string]$Domain = "localhost")
    if (Get-Command openssl -ErrorAction SilentlyContinue) {
        openssl req -x509 -newkey rsa:2048 -nodes `
            -keyout "$Domain.key" -out "$Domain.crt" `
            -days 365 -subj "/CN=$Domain"
        Write-Host "Generated $Domain.crt and $Domain.key (valid 365 days)"
    } else {
        $cert = New-SelfSignedCertificate -DnsName $Domain, "127.0.0.1" -CertStoreLocation "Cert:\CurrentUser\My" -NotAfter (Get-Date).AddDays(365)
        Export-Certificate -Cert $cert -FilePath "$Domain.cer" | Out-Null
        Write-Host "Generated $Domain.cer (Windows CertStore thumbprint: $($cert.Thumbprint))"
    }
}

# Generate a random hex secret / API key (default 32 bytes = 64 hex chars)
# Usage: randhex [bytes]
function randhex {
    param([int]$Bytes = 32)
    $buf = New-Object byte[] $Bytes
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $rng.GetBytes($buf)
    ($buf | ForEach-Object { $_.ToString("x2") }) -join ""
}
