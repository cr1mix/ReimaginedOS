# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
param([Parameter(Mandatory = $true)][ValidateSet('Before', 'After')][string]$Key)
$ErrorActionPreference = 'Stop'
$root = 'HKLM:\SOFTWARE\ReimaginedOS'
$mine = Join-Path $root $Key
try {
    if (Test-Path -LiteralPath $mine) { Write-Output "$Key is already recorded"; exit 0 }
    if ($Key -eq 'Before') {
        $installed = (Get-ItemProperty -LiteralPath $root -Name Installed -ErrorAction SilentlyContinue).Installed
        $backup = Join-Path $env:SystemDrive 'ReimaginedOS-ServiceBackup\windows-default-services.reg'
        if ($installed -eq 1 -or (Test-Path -LiteralPath $backup)) { Write-Output 'ReimaginedOS was applied before, nothing to record'; exit 0 }
    }
    elseif (-not (Test-Path -LiteralPath (Join-Path $root 'Before'))) { Write-Output 'no Before to compare with'; exit 0 }

    $own = @('AME*', 'TrustedUninstaller*', 'reimaginedos_toolbox', 'powershell', 'conhost', 'cmd', 'WmiPrvSE')
    $all = @(Get-Process)
    $tools = @($all | Where-Object { $n = $_.ProcessName; @($own | Where-Object { $n -like $_ }).Count -gt 0 })
    $os = Get-CimInstance Win32_OperatingSystem
    $used = ($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / 1KB
    $toolMB = ($tools | Measure-Object -Property PrivateMemorySize64 -Sum).Sum / 1MB
    $services = @(Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Running' }).Count

    New-Item -Path $mine -Force | Out-Null
    $values = @{ Processes = $all.Count - $tools.Count; Services = $services; MemoryMB = [int][Math]::Max(1, $used - $toolMB) }
    foreach ($v in $values.GetEnumerator()) { New-ItemProperty -LiteralPath $mine -Name $v.Key -Value ([int]$v.Value) -PropertyType DWord -Force | Out-Null }
    Write-Output ("{0}: {1} processes, {2} services, {3} MB" -f $Key, $values.Processes, $values.Services, $values.MemoryMB)
}
catch { Write-Output ("$Key could not be recorded: " + $_.Exception.Message) }
exit 0
