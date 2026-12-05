param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$nicClass = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
$snapFile = Join-Path $env:ProgramData 'ReimaginedOS\nic-green-ethernet.json'
$skipRx = 'WAN Miniport|Kernel Debug|Virtual|Loopback|Teredo|ISATAP|6to4|Bluetooth|Wlan|Wi-Fi|Wifi|Wireless|802\.11|Hyper-V|VPN|TAP-'
$props = @('*EEE', 'EEELinkAdvertisement', '*SelectiveSuspend')

function Get-WiredNics {
    foreach ($k in @(Get-ChildItem -LiteralPath $nicClass -ErrorAction SilentlyContinue)) {
        if ($k.PSChildName -notmatch '^\d{4}$') { continue }
        $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue
        $dd = [string]$p.DriverDesc; $cid = [string]$p.ComponentId
        if (-not $dd -or $dd -match $skipRx) { continue }
        if (-not $cid -or $cid -match '^(ROOT|SWD)\\' -or $cid -match '^ms_') { continue }
        $k.PSPath
    }
}

if ($Mode -eq 'Status') {
    $found = $false
    foreach ($n in @(Get-WiredNics)) {
        try { if ([string](Get-ItemProperty -LiteralPath $n -Name '*EEE' -ErrorAction Stop).'*EEE' -eq '0') { $found = $true } } catch {}
    }
    'DET|net_green|' + $(if ($found) { 'on' } else { 'off' })
    exit 0
}

function Read-Value([string]$path, [string]$name) {
    try {
        $key = Get-Item -LiteralPath $path -ErrorAction Stop
        if ($key.GetValueNames() -notcontains $name) { return $null }
        return [pscustomobject]@{ Kind = [string]$key.GetValueKind($name); Value = $key.GetValue($name) }
    } catch { return $null }
}

if ($Mode -eq 'On') {
    $snap = @()
    if (Test-Path -LiteralPath $snapFile) { try { $snap = @(Get-Content -LiteralPath $snapFile -Raw | ConvertFrom-Json) } catch { $snap = @() } }
    $known = @{}; foreach ($e in $snap) { $known[$e.Path + '|' + $e.Name] = $true }
    $nics = @(Get-WiredNics); $changed = 0
    foreach ($n in $nics) {
        foreach ($prop in $props) {
            $b = Read-Value $n $prop
            if ($null -eq $b) { continue }
            if (-not $known.ContainsKey($n + '|' + $prop)) {
                $snap += [pscustomobject]@{ Path = $n; Name = $prop; Kind = $b.Kind; Before = $b.Value }
                $known[$n + '|' + $prop] = $true
            }
            $kind = $(if ($b.Kind -eq 'DWord') { 'DWord' } else { 'String' })
            Set-ItemProperty -LiteralPath $n -Name $prop -Value $(if ($kind -eq 'DWord') { 0 } else { '0' }) -Type $kind -Force -ErrorAction SilentlyContinue
            $changed++
        }
    }
    New-Item -ItemType Directory -Force -Path (Split-Path $snapFile) | Out-Null
    try { ConvertTo-Json -InputObject @($snap) -Depth 4 | Out-File -LiteralPath $snapFile -Encoding ascii -Force } catch {}
    Write-Output ('Wired NIC link power saving off, original values saved (EEE, selective suspend; reconnect the cable or reboot): ' + $changed + ' setting(s) on ' + $nics.Count + ' adapter(s)')
} else {
    $restored = 0
    if (Test-Path -LiteralPath $snapFile) {
        try {
            foreach ($e in @(Get-Content -LiteralPath $snapFile -Raw | ConvertFrom-Json)) {
                if (-not $e.Path -or -not (Test-Path -LiteralPath $e.Path)) { continue }
                if ([string]$e.Kind -eq 'DWord') { Set-ItemProperty -LiteralPath $e.Path -Name $e.Name -Value ([int]$e.Before) -Type DWord -Force -ErrorAction SilentlyContinue }
                else { Set-ItemProperty -LiteralPath $e.Path -Name $e.Name -Value ([string]$e.Before) -Type String -Force -ErrorAction SilentlyContinue }
                $restored++
            }
            Remove-Item -LiteralPath $snapFile -Force -ErrorAction SilentlyContinue
        } catch {}
    }
    if ($restored -eq 0) {
        foreach ($n in @(Get-WiredNics)) {
            foreach ($prop in $props) {
                $b = Read-Value $n $prop
                if ($b -and $b.Kind -eq 'DWord') { Remove-ItemProperty -LiteralPath $n -Name $prop -Force -ErrorAction SilentlyContinue; Set-ItemProperty -LiteralPath $n -Name $prop -Value '1' -Type String -Force -ErrorAction SilentlyContinue }
            }
        }
    }
    Write-Output 'NIC link power saving restored (saved driver values, reboot or reconnect to apply)'
}
exit 0
