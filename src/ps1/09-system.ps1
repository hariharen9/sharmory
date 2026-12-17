#########################################################################
# 9. SYSTEM & PROCESS
#########################################################################

# Show current physical memory usage
function mem {
    Get-CimInstance Win32_OperatingSystem |
        Select-Object @{N = "TotalGB"; E = { [math]::Round($_.TotalVisibleMemorySize / 1MB, 2) } },
                      @{N = "FreeGB"; E = { [math]::Round($_.FreePhysicalMemory / 1MB, 2) } }
}

# Show a snapshot of current CPU/process activity
function cpu {
    Get-Process | Sort-Object CPU -Descending | Select-Object -First 15 Name, CPU, Id | Format-Table -AutoSize
}

# Show the process tree for a given PID
# Usage: pidtree <pid>
function pidtree {
    param([Parameter(Mandatory)][int]$ProcessId)
    Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -eq $ProcessId -or $_.ParentProcessId -eq $ProcessId } |
        Select-Object ProcessId, ParentProcessId, Name | Format-Table -AutoSize
}

# Print the current date and time
function now {
    Get-Date -Format "yyyy-MM-dd HH:mm:ss"
}

# Simple countdown timer with a beep when done
# Usage: timer <seconds> [label]
function timer {
    param([Parameter(Mandatory)][int]$Seconds, [string]$Label = "Timer")
    for ($s = $Seconds; $s -gt 0; $s--) {
        Write-Host -NoNewline ("`r{0}: {1:D2}:{2:D2} " -f $Label, [int]($s / 60), ($s % 60))
        Start-Sleep -Seconds 1
    }
    Write-Host "`r$Label`: done!            "
    [console]::beep(800, 400)
}

# Disk usage summary for a path
# Usage: diskusage [path]
function diskusage {
    param([string]$Path = ".")
    Write-Host "=== Filesystem usage ==="
    Get-PSDrive -PSProvider FileSystem | Format-Table Name, @{N = "UsedGB"; E = { [math]::Round(($_.Used / 1GB), 2) } }, @{N = "FreeGB"; E = { [math]::Round(($_.Free / 1GB), 2) } } -AutoSize
    Write-Host "=== Largest directories under $Path ==="
    Get-ChildItem $Path -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        $size = (Get-ChildItem $_.FullName -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
        [PSCustomObject]@{ Name = $_.Name; SizeMB = [math]::Round(($size / 1MB), 2) }
    } | Sort-Object SizeMB -Descending | Select-Object -First 20 | Format-Table -AutoSize
}

# Diff two .env files by key
# Usage: envdiff <file1> <file2>
function envdiff {
    param(
        [Parameter(Mandatory)][string]$FileA,
        [Parameter(Mandatory)][string]$FileB
    )
    if (-not (Test-Path $FileA)) { Write-Host "Not found: $FileA"; return }
    if (-not (Test-Path $FileB)) { Write-Host "Not found: $FileB"; return }
    $parse = {
        param($p)
        $h = @{}
        Get-Content $p | ForEach-Object {
            if ($_ -match '^\s*$' -or $_ -match '^\s*#') { return }
            if ($_ -notmatch '^[A-Za-z_][A-Za-z0-9_]*=') { return }
            $h[$_.Substring(0, $_.IndexOf("="))] = $_.Substring($_.IndexOf("=") + 1)
        }
        $h
    }
    $a = & $parse $FileA
    $b = & $parse $FileB
    $changed = 0
    foreach ($k in $a.Keys) {
        if (-not $b.ContainsKey($k)) {
            Write-Host ("  - {0}={1}" -f $k, $a[$k])
            $changed++
        } elseif ($a[$k] -ne $b[$k]) {
            Write-Host ("  ~ {0}: {1} -> {2}" -f $k, $a[$k], $b[$k])
            $changed++
        }
    }
    foreach ($k in $b.Keys) {
        if (-not $a.ContainsKey($k)) {
            Write-Host ("  + {0}={1}" -f $k, $b[$k])
            $changed++
        }
    }
    if ($changed -eq 0) {
        Write-Host "  No differences found."
    } else {
        Write-Host ("  {0} difference(s) between {1} and {2}" -f $changed, $FileA, $FileB)
    }
}

# Listening TCP ports with process name and PID
function ports {
    Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue |
        Sort-Object LocalPort |
        ForEach-Object {
            $proc = Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue
            [PSCustomObject]@{
                Proto   = "TCP"
                Port    = $_.LocalPort
                Process = $proc.ProcessName
                PID     = $_.OwningProcess
            }
        } | Format-Table -AutoSize
}

# One-screen system summary
function sysinfo {
    $os = Get-CimInstance Win32_OperatingSystem
    $cs = Get-CimInstance Win32_ComputerSystem
    $cpuInfo = Get-CimInstance Win32_Processor | Select-Object -First 1
    Write-Host "======================================="
    Write-Host "          System Information"
    Write-Host "======================================="
    Write-Host ("  OS       : {0}" -f $os.Caption)
    Write-Host ("  Version  : {0}" -f $os.Version)
    Write-Host ("  CPU      : {0}" -f $cpuInfo.Name)
    Write-Host ("  Cores    : {0} logical" -f $cs.NumberOfLogicalProcessors)
    Write-Host ("  RAM      : {0:N1} GB total" -f ($cs.TotalPhysicalMemory / 1GB))
    Write-Host ("  Uptime   : {0}" -f (New-TimeSpan -Start $os.LastBootUpTime -End (Get-Date)).ToString())
    Write-Host ""
    Write-Host "  Disk usage:"
    Get-PSDrive -PSProvider FileSystem | ForEach-Object {
        Write-Host ("    {0}: used {1:N1} GB / free {2:N1} GB" -f $_.Name, ($_.Used / 1GB), ($_.Free / 1GB))
    }
}

# Fuzzy-pick a running process and kill it
# Usage: fkill
function fkill {
    if (-not (Test-SharmoryDependency fzf)) { return }
    $selected = Get-Process | ForEach-Object {
        "{0,6}  {1}" -f $_.Id, $_.ProcessName
    } | fzf --prompt="kill> "
    if (-not $selected) { return }
    $pid = ($selected.TrimStart() -split '\s+')[0]
    try {
        Stop-Process -Id $pid -Force -ErrorAction Stop
        Write-Host "Killed PID $pid"
    } catch {
        Write-Host "Failed to kill PID ${pid}: $_"
    }
}

# List all listening ports; flag any bound to 0.0.0.0 / :: as externally exposed
# Usage: openports
function openports {
    "{0,-8} {1,-10} {2,-25} {3}" -f "Proto", "Port", "Process", "Exposure"
    "{0,-8} {1,-10} {2,-25} {3}" -f "-----", "----", "-------", "--------"
    Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | ForEach-Object {
        $addr   = $_.LocalAddress
        $port   = $_.LocalPort
        $expose = if ($addr -in @("0.0.0.0", "::")) { "!! EXPOSED" } else { "localhost" }
        $procName = try {
            (Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue).ProcessName
        } catch { "?" }
        "{0,-8} {1,-10} {2,-25} {3}" -f "TCP", $port, $procName, $expose
    } | Sort-Object { [int]($_ -split '\s+')[1] }
}

# Live CPU load monitor — refreshes every second until Ctrl-C
# Usage: cpuwatch [interval-seconds]
function cpuwatch {
    param([int]$Interval = 1)
    Write-Host "CPU load monitor (Ctrl-C to stop) — refresh every ${Interval}s"
    Write-Host ""
    while ($true) {
        $load = (Get-CimInstance Win32_Processor |
            Measure-Object -Property LoadPercentage -Average).Average
        Write-Host -NoNewline ("`r  CPU busy: {0,3}%   " -f [int]$load)
        Start-Sleep -Seconds $Interval
    }
}

# Live memory usage monitor — refreshes every second until Ctrl-C
# Usage: memwatch [interval-seconds]
function memwatch {
    param([int]$Interval = 1)
    Write-Host "Memory monitor (Ctrl-C to stop) — refresh every ${Interval}s"
    Write-Host ""
    while ($true) {
        $os      = Get-CimInstance Win32_OperatingSystem
        $totalMB = [math]::Round($os.TotalVisibleMemorySize / 1KB, 0)
        $freeMB  = [math]::Round($os.FreePhysicalMemory      / 1KB, 0)
        $usedMB  = $totalMB - $freeMB
        $pct     = [math]::Round(($usedMB / $totalMB) * 100, 0)
        Write-Host -NoNewline ("`r  used {0} MB / total {1} MB ({2}%)   " -f $usedMB, $totalMB, $pct)
        Start-Sleep -Seconds $Interval
    }
}


# Check status of a Windows service
# Usage: svcstatus <service>
function svcstatus {
    param([Parameter(Mandatory)][string]$ServiceName)
    Get-Service -Name $ServiceName -ErrorAction SilentlyContinue | Format-Table Name, Status, StartType -AutoSize
}

# Restart a Windows service
# Usage: svcrestart <service>
function svcrestart {
    param([Parameter(Mandatory)][string]$ServiceName)
    Restart-Service -Name $ServiceName
}

# Show recent Windows Event Log entries for a log/source
# Usage: jlogs <log-or-provider>
function jlogs {
    param([Parameter(Mandatory)][string]$Source)
    Get-WinEvent -LogName Application -MaxEvents 25 -ErrorAction SilentlyContinue |
        Where-Object { $_.ProviderName -like "*$Source*" } |
        Format-Table TimeCreated, LevelDisplayName, Message -AutoSize
}
