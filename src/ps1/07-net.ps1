#########################################################################
# 7. NETWORKING & APIs
#########################################################################

# Print your public-facing IP address
function myip {
    (Invoke-RestMethod "https://ifconfig.me")
}

# Print your local network IP address
function localip {
    (Get-NetIPAddress -AddressFamily IPv4 |
        Where-Object { $_.InterfaceAlias -notmatch 'Loopback' -and $_.IPAddress -notlike '169.254*' } |
        Select-Object -First 1).IPAddress
}

# Find and kill whatever process is listening on the given port(s)
# Usage: killport <port> [port ...]
function killport {
    param([Parameter(Mandatory)][int[]]$Ports)
    foreach ($port in $Ports) {
        $conns = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
        if (-not $conns) {
            Write-Host "[X] Nothing is listening on port $port."
            continue
        }
        foreach ($conn in $conns) {
            Write-Host "[*] Found process (PID: $($conn.OwningProcess)) using port $port."
            Stop-Process -Id $conn.OwningProcess -Force
            Write-Host "[OK] Port $port is now free."
        }
    }
}

# Show which process is listening on a given TCP port
# Usage: portwho <port>
function portwho {
    param([Parameter(Mandatory)][int]$Port)
    Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
        ForEach-Object {
            $proc = Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue
            [PSCustomObject]@{ Port = $Port; PID = $_.OwningProcess; Process = $proc.ProcessName }
        }
}

# Look up A, CNAME, and MX records for a domain
# Usage: dnscheck <domain>
function dnscheck {
    param([Parameter(Mandatory)][string]$Domain)
    Write-Host "A records:"
    Resolve-DnsName $Domain -Type A -ErrorAction SilentlyContinue | Select-Object -ExpandProperty IPAddress
    Write-Host "`nCNAME:"
    Resolve-DnsName $Domain -Type CNAME -ErrorAction SilentlyContinue | Select-Object -ExpandProperty NameHost
    Write-Host "`nMX records:"
    Resolve-DnsName $Domain -Type MX -ErrorAction SilentlyContinue | Select-Object -ExpandProperty NameExchange
}

# Fetch just the HTTP status code for a URL and describe what it means
# Usage: httpstatus <url>
function httpstatus {
    param([Parameter(Mandatory)][string]$Url)
    try {
        $resp = Invoke-WebRequest -Uri $Url -Method Head -UseBasicParsing -ErrorAction Stop
        $code = [int]$resp.StatusCode
    } catch {
        $code = [int]$_.Exception.Response.StatusCode
    }
    $msg = switch -Regex ($code) {
        '^2' { "OK" }
        '^3' { "Redirect" }
        '401|403' { "Auth/permission issue" }
        '404' { "Not found" }
        '^5' { "Server error" }
        default { "Unknown" }
    }
    Write-Host "$code - $msg"
}

# Hit a URL, pretty-print JSON response, and show timing/status
# Usage: apihit <url>
function apihit {
    param([Parameter(Mandatory)][string]$Url)
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $resp = Invoke-WebRequest -Uri $Url -UseBasicParsing
    $sw.Stop()
    try {
        $resp.Content | ConvertFrom-Json | ConvertTo-Json -Depth 10
    } catch {
        $resp.Content
    }
    Write-Host "`n[Time] $($sw.Elapsed.TotalSeconds)s | status: $($resp.StatusCode)"
}

# Flush the local DNS cache
function flushdns {
    Clear-DnsClientCache
    Write-Host "DNS cache flushed."
}

# Show weather for a location via wttr.in
# Usage: weather [location]
function weather {
    param([string]$Location = "")
    (Invoke-WebRequest "https://wttr.in/$Location" -UseBasicParsing).Content
}

# Quick TCP reachability check on host:port
# Usage: tcpcheck <host> <port>
function tcpcheck {
    param([Parameter(Mandatory)][string]$HostName, [Parameter(Mandatory)][int]$Port)
    $result = Test-NetConnection -ComputerName $HostName -Port $Port -WarningAction SilentlyContinue
    if ($result.TcpTestSucceeded) {
        Write-Host "[OK] ${HostName}:${Port} is reachable"
    } else {
        Write-Host "[X] ${HostName}:${Port} is not reachable"
    }
}

# Shorten a URL using is.gd
# Usage: shorten <url>
function shorten {
    param([Parameter(Mandatory)][string]$Url)
    Invoke-RestMethod ('https://is.gd/create.php?format=simple&url=' + $Url)
}

# Check a domain's TLS certificate expiry date and days remaining
# Usage: certcheck <domain>
function certcheck {
    param([Parameter(Mandatory)][string]$Domain)
    try {
        $req = [Net.HttpWebRequest]::Create("https://$Domain")
        $req.AllowAutoRedirect = $false
        $req.Timeout = 10000
        $resp = $req.GetResponse()
        $resp.Dispose()
        $cert = [Security.Cryptography.X509Certificates.X509Certificate2]$req.ServicePoint.Certificate
        $expiry = [DateTime]::Parse($cert.GetExpirationDateString())
        $days = ($expiry - (Get-Date)).Days
        Write-Host "Expires : $expiry"
        Write-Host "Days remaining: $days"
    } catch {
        Write-Host "Could not retrieve certificate for ${Domain}: $_"
    }
}

# Show TLS certificate chain subject/issuer/expiry for a domain
# Usage: tlscheck <domain>
function tlscheck {
    param([Parameter(Mandatory)][string]$Domain)
    try {
        $req = [Net.HttpWebRequest]::Create("https://$Domain")
        $req.AllowAutoRedirect = $false
        $req.Timeout = 10000
        $null = $req.GetResponse()
        $chain = [Security.Cryptography.X509Certificates.X509Chain]::new()
        $cert  = [Security.Cryptography.X509Certificates.X509Certificate2]$req.ServicePoint.Certificate
        $null  = $chain.Build($cert)
        foreach ($el in $chain.ChainElements) {
            $c = $el.Certificate
            Write-Host ("  Subject : {0}" -f $c.Subject)
            Write-Host ("  Issuer  : {0}" -f $c.Issuer)
            Write-Host ("  Expires : {0}" -f $c.NotAfter)
            Write-Host ""
        }
    } catch {
        Write-Host "Could not retrieve certificate chain for ${Domain}: $_"
    }
}

# Scan a range of TCP ports on a host using Test-NetConnection
# Usage: portscan <host> <start-port> [end-port]
function portscan {
    param(
        [Parameter(Mandatory)][string]$HostName,
        [Parameter(Mandatory)][int]$StartPort,
        [int]$EndPort = 0
    )
    if ($EndPort -eq 0) { $EndPort = $StartPort }
    Write-Host "Scanning $HostName ports $StartPort-$EndPort ..."
    for ($p = $StartPort; $p -le $EndPort; $p++) {
        $result = Test-NetConnection -ComputerName $HostName -Port $p -WarningAction SilentlyContinue
        if ($result.TcpTestSucceeded) {
            Write-Host ("  [open] {0}" -f $p)
        }
    }
    Write-Host "Done."
}

# Look up an IP address's geolocation and ASN via ipinfo.io (no key needed for basic data)
# Usage: ipinfo [ip]   (omit ip for your own public IP)
function ipinfo {
    param([string]$Target = "")
    $url = if ($Target) { "https://ipinfo.io/$Target/json" } else { "https://ipinfo.io/json" }
    try {
        $data = Invoke-RestMethod $url -ErrorAction Stop
        $data | Format-List
    } catch {
        Write-Host "ipinfo request failed: $_"
    }
}

# Send a few pings and print reachability
# Usage: pingcheck <host>
function pingcheck {
    param([Parameter(Mandatory)][string]$HostName)
    Write-Host "Pinging $HostName (5 packets)..."
    Test-Connection -ComputerName $HostName -Count 5 -ErrorAction SilentlyContinue
}

# List Host entries from ~/.ssh/config
function sshconfig {
    $cfg = Join-Path $HOME ".ssh\config"
    if (-not (Test-Path $cfg)) {
        Write-Host "No ~/.ssh/config found."
        return
    }
    $hostName = $null; $hostname = $null; $user = $null; $port = $null
    function Write-SharmorySshHost {
        if ($script:SshHost -and $script:SshHostname) {
            $who = if ($script:SshUser) { "$($script:SshUser)@" } else { "" }
            $p = if ($script:SshPort) { ":$($script:SshPort)" } else { "" }
            Write-Host ("  {0,-20} -> {1}{2}{3}" -f $script:SshHost, $who, $script:SshHostname, $p)
        }
    }
    $script:SshHost = $null; $script:SshHostname = $null; $script:SshUser = $null; $script:SshPort = $null
    Get-Content $cfg | ForEach-Object {
        $line = $_.TrimEnd()
        if ($line -match '^[Hh]ost\s+(\S+)') {
            Write-SharmorySshHost
            $script:SshHost = $Matches[1]
            $script:SshHostname = $null; $script:SshUser = $null; $script:SshPort = $null
        } elseif ($line -match '^\s*HostName\s+(\S+)') {
            $script:SshHostname = $Matches[1]
        } elseif ($line -match '^\s*User\s+(\S+)') {
            $script:SshUser = $Matches[1]
        } elseif ($line -match '^\s*Port\s+(\S+)') {
            $script:SshPort = $Matches[1]
        }
    }
    Write-SharmorySshHost
}

# Show HTTP response headers for a URL
# Usage: headers <url>
function headers {
    param([Parameter(Mandatory)][string]$Url)
    $resp = Invoke-WebRequest -Uri $Url -Method Head -UseBasicParsing
    $resp.Headers.GetEnumerator() | ForEach-Object { "{0}: {1}" -f $_.Key, $_.Value }
}

# Toggle http_proxy / https_proxy env vars
# Usage: proxy on [host:port]  |  proxy off  |  proxy status
function proxy {
    param([string]$Action = "status", [string]$Address)
    switch ($Action) {
        "on" {
            if (-not $Address) { $Address = "http://127.0.0.1:8080" }
            $env:http_proxy = $Address
            $env:https_proxy = $Address
            $env:HTTP_PROXY = $Address
            $env:HTTPS_PROXY = $Address
            $env:no_proxy = "localhost,127.0.0.1,::1"
            $env:NO_PROXY = $env:no_proxy
            Write-Host "Proxy ON -> $Address"
        }
        "off" {
            Remove-Item Env:http_proxy, Env:https_proxy, Env:HTTP_PROXY, Env:HTTPS_PROXY, Env:no_proxy, Env:NO_PROXY -ErrorAction SilentlyContinue
            Write-Host "Proxy OFF."
        }
        "status" {
            $hp = $env:http_proxy; if (-not $hp) { $hp = "<not set>" }
            $hsp = $env:https_proxy; if (-not $hsp) { $hsp = "<not set>" }
            Write-Host "http_proxy  = $hp"
            Write-Host "https_proxy = $hsp"
        }
        default {
            Write-Host "Usage: proxy <on [host:port]|off|status>"
        }
    }
}


# Sync a directory using rsync (or robocopy for local paths on Windows)
# Usage: syncdir <src> <dest>
function syncdir {
    param(
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$Destination
    )
    if (Get-Command rsync -ErrorAction SilentlyContinue) {
        rsync -avz --progress $Source $Destination
    } elseif ($Source -notmatch ':' -and $Destination -notmatch ':') {
        robocopy $Source $Destination /MIR /Z /FFT /NP
    } else {
        Write-Host "[!] 'rsync' is required for remote sync. Install rsync or use scpup." -ForegroundColor Yellow
    }
}

# Copy a file or directory to a remote host via scp
# Usage: scpup <local-path> <user@host:remote-path>
function scpup {
    param(
        [Parameter(Mandatory)][string]$LocalPath,
        [Parameter(Mandatory)][string]$RemoteDest
    )
    if (-not (Test-SharmoryDependency scp)) { return }
    if (Test-Path $LocalPath -PathType Container) {
        scp -r $LocalPath $RemoteDest
    } else {
        scp $LocalPath $RemoteDest
    }
}

# Subnet / CIDR calculator (network, broadcast, netmask, usable range, hosts)
# Usage: cidr <ip/prefix>
function cidr {
    param([Parameter(Mandatory)][string]$Cidr)
    if ($Cidr -notmatch '^(\d+\.\d+\.\d+\.\d+)/(\d+)$') {
        Write-Host "Invalid CIDR (expected IPv4/prefix, e.g. 192.168.1.0/24)"
        return
    }
    $ipStr = $Matches[1]
    $prefix = [int]$Matches[2]
    if ($prefix -lt 0 -or $prefix -gt 32) {
        Write-Host "Invalid prefix length: $prefix"
        return
    }
    $bytes = ([System.Net.IPAddress]::Parse($ipStr)).GetAddressBytes()
    [array]::Reverse($bytes)
    $ipInt = [BitConverter]::ToUInt32($bytes, 0)
    $allOnes = [uint64]4294967295
    $maskInt = if ($prefix -eq 0) { [uint32]0 } else { [uint32](($allOnes -shl (32 - $prefix)) -band $allOnes) }
    $netInt = $ipInt -band $maskInt
    $bcastInt = $netInt -bor ([uint32]($allOnes -bxor [uint64]$maskInt))

    $toIp = {
        param([uint32]$v)
        $b = [BitConverter]::GetBytes($v)
        [array]::Reverse($b)
        ([System.Net.IPAddress]::new($b)).ToString()
    }

    Write-Output ("Network   : {0}/{1}" -f (& $toIp $netInt), $prefix)
    Write-Output ("Netmask   : {0}" -f (& $toIp $maskInt))
    Write-Output ("Broadcast : {0}" -f (& $toIp $bcastInt))
    $total = [math]::Pow(2, 32 - $prefix)
    if ($prefix -le 30) {
        Write-Output ("Usable    : {0} - {1} ({2} hosts)" -f (& $toIp ($netInt + 1)), (& $toIp ($bcastInt - 1)), ($total - 2))
    } else {
        Write-Output ("Addresses : {0}" -f $total)
    }
}

# Compare DNS A record propagation across 1.1.1.1, 8.8.8.8, and 9.9.9.9
# Usage: dnsprop <domain>
function dnsprop {
    param([Parameter(Mandatory)][string]$Domain)
    foreach ($resolver in @("1.1.1.1", "8.8.8.8", "9.9.9.9")) {
        $ans = (Resolve-DnsName -Name $Domain -Type A -Server $resolver -ErrorAction SilentlyContinue |
            Where-Object { $_.IPAddress } | Select-Object -ExpandProperty IPAddress) -join " "
        if (-not $ans) { $ans = "(no A record)" }
        Write-Output ("{0,-10} -> {1}" -f $resolver, $ans)
    }
}

# Open a quick SSH local port-forward tunnel
# Usage: sshtunnel <local-port> <user@host> <remote-port>
function sshtunnel {
    param(
        [Parameter(Mandatory)][int]$LocalPort,
        [Parameter(Mandatory)][string]$TargetHost,
        [Parameter(Mandatory)][int]$RemotePort
    )
    if (-not (Test-SharmoryDependency ssh)) { return }
    Write-Host "Tunneling localhost:$LocalPort -> $TargetHost (127.0.0.1:$RemotePort) [Ctrl+C to stop]..."
    ssh -N -L "${LocalPort}:127.0.0.1:${RemotePort}" $TargetHost
}
