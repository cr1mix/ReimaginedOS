param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$nicClass = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
$usbRoot = 'HKLM:\SYSTEM\CurrentControlSet\Enum\USB'
$snapFile = Join-Path $env:ProgramData 'ReimaginedOS\input-latency-pack.json'
$skipRx = 'WAN Miniport|Kernel Debug|Virtual|Loopback|Teredo|ISATAP|6to4|Bluetooth|Wlan|Wi-Fi|Wifi|Wireless|802\.11|Hyper-V|VPN|TAP-'
$nicProps = @('*EEE','AdvancedEEE','EnableGreenEthernet','EnablePME','ULPMode','EnableSavePowerNow','ReduceSpeedOnPowerDown','WakeOnMagicPacket','WakeOnPattern','WolShutdownLinkSpeed','EnableWakeOnLan')
$usbProps = @('EnhancedPowerManagementEnabled','SelectiveSuspendEnabled','AllowIdleIrpInD3')

function Get-WiredNics {
    foreach ($k in @(Get-ChildItem -LiteralPath $nicClass -ErrorAction SilentlyContinue)) {
        if ($k.PSChildName -notmatch '^\d{4}$') { continue }
        $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue
        $dd = [string]$p.DriverDesc; $cid = [string]$p.ComponentId
        if (-not $dd -or $dd -match $skipRx) { continue }
        if ($cid -match '^(ROOT|SWD)\\' -or $cid -match '^ms_') { continue }
        $k.PSPath
    }
}

if ($Mode -eq 'Status') {
    $found = $false
    foreach ($n in @(Get-WiredNics)) {
        try { if ((Get-ItemProperty -LiteralPath $n -Name 'PnPCapabilities' -ErrorAction Stop).PnPCapabilities -eq 24) { $found = $true } } catch {}
    }
    'DET|latency_pack|' + $(if ($found) { 'on' } else { 'off' })
    exit 0
}

function Read-Value([string]$path, [string]$name) {
    try {
        $key = Get-Item -LiteralPath $path -ErrorAction Stop
        if ($key.GetValueNames() -notcontains $name) { return $null }
        $kind = [string]$key.GetValueKind($name)
        $val = $key.GetValue($name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        if ($kind -eq 'Binary') { $val = @([byte[]]$val | ForEach-Object { [int]$_ }) }
        return [pscustomobject]@{ Kind = $kind; Value = $val }
    } catch { return $null }
}

if ($Mode -eq 'On') {
    $snap = @()
    if (Test-Path -LiteralPath $snapFile) { try { $snap = @(Get-Content -LiteralPath $snapFile -Raw | ConvertFrom-Json) } catch { $snap = @() } }
    $known = @{}; foreach ($e in $snap) { $known[$e.Path + '|' + $e.Name] = $true }
    $changes = @()
    $nics = @(Get-WiredNics)
    foreach ($n in $nics) {
        $changes += ,@($n, 'PnPCapabilities', 24, 'DWord')
        foreach ($prop in $nicProps) {
            if ($null -ne (Read-Value $n $prop)) { $changes += ,@($n, $prop, '0', 'String') }
        }
    }
    $usbCount = 0
    foreach ($dev in @(Get-ChildItem -LiteralPath $usbRoot -ErrorAction SilentlyContinue)) {
        foreach ($inst in @(Get-ChildItem -LiteralPath $dev.PSPath -ErrorAction SilentlyContinue)) {
            $params = Join-Path $inst.PSPath 'Device Parameters'
            if (-not (Test-Path -LiteralPath $params)) { continue }
            foreach ($prop in $usbProps) { $changes += ,@($params, $prop, 0, 'DWord') }
            $usbCount++
        }
    }
    $added = $false
    foreach ($c in $changes) {
        if ($known.ContainsKey($c[0] + '|' + $c[1])) { continue }
        $b = Read-Value $c[0] $c[1]
        $snap += [pscustomobject]@{ Path = $c[0]; Name = $c[1]; Kind = $(if ($b) { $b.Kind } else { $null }); Before = $(if ($b) { $b.Value } else { $null }) }
        $known[$c[0] + '|' + $c[1]] = $true
        $added = $true
    }
    if ($added) {
        New-Item -ItemType Directory -Force -Path (Split-Path $snapFile) | Out-Null
        try { ConvertTo-Json -InputObject @($snap) -Depth 4 | Out-File -LiteralPath $snapFile -Encoding ascii -Force } catch {}
    }
    foreach ($c in $changes) { Set-ItemProperty -LiteralPath $c[0] -Name $c[1] -Value $c[2] -Type $c[3] -Force -ErrorAction SilentlyContinue }
    Write-Output ('Device power saving off, original values saved (reconnect devices or reboot; costs battery on laptops): ' + $nics.Count + ' wired NIC(s), ' + $usbCount + ' USB device(s)')
} else {
    $restored = 0
    if (Test-Path -LiteralPath $snapFile) {
        try {
            foreach ($e in @(Get-Content -LiteralPath $snapFile -Raw | ConvertFrom-Json)) {
                if (-not $e.Path -or -not (Test-Path -LiteralPath $e.Path)) { continue }
                if ($null -eq $e.Kind) { Remove-ItemProperty -LiteralPath $e.Path -Name $e.Name -Force -ErrorAction SilentlyContinue }
                else {
                    $v = $e.Before
                    switch ([string]$e.Kind) {
                        'DWord'       { $v = [int64]$v; if ($v -gt [int32]::MaxValue) { $v = [int32]($v - 4294967296) } else { $v = [int32]$v } }
                        'QWord'       { $v = [int64]$v }
                        'Binary'      { $v = [byte[]]@($v) }
                        'MultiString' { $v = [string[]]@($v) }
                        default       { $v = [string]$v }
                    }
                    Set-ItemProperty -LiteralPath $e.Path -Name $e.Name -Value $v -Type ([string]$e.Kind) -Force -ErrorAction SilentlyContinue
                }
                $restored++
            }
            Remove-Item -LiteralPath $snapFile -Force -ErrorAction SilentlyContinue
        } catch {}
    }
    if ($restored -eq 0) {
        foreach ($n in @(Get-WiredNics)) {
            try { if ((Get-ItemProperty -LiteralPath $n -Name 'PnPCapabilities' -ErrorAction Stop).PnPCapabilities -eq 24) { Remove-ItemProperty -LiteralPath $n -Name 'PnPCapabilities' -Force -ErrorAction SilentlyContinue } } catch {}
        }
        foreach ($dev in @(Get-ChildItem -LiteralPath $usbRoot -ErrorAction SilentlyContinue)) {
            foreach ($inst in @(Get-ChildItem -LiteralPath $dev.PSPath -ErrorAction SilentlyContinue)) {
                $params = Join-Path $inst.PSPath 'Device Parameters'
                foreach ($prop in ($usbProps + 'DeviceSelectiveSuspended')) { Remove-ItemProperty -LiteralPath $params -Name $prop -Force -ErrorAction SilentlyContinue }
            }
        }
    }
    Write-Output 'Device power management restored (saved values put back, reboot to apply)'
}
exit 0
