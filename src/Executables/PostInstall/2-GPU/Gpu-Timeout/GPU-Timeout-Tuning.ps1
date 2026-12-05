param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$k = 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'
if ($Mode -eq 'Status') {
    try { $v = (Get-ItemProperty -LiteralPath $k -Name 'TdrDelay' -ErrorAction Stop).TdrDelay } catch { $v = 2 }
    'DET|gpu_tdr|' + $(if ($v -ge 8) { 'on' } else { 'off' })
    exit 0
}
if ($Mode -eq 'On') {
    if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force | Out-Null }
    Set-ItemProperty -Path $k -Name 'TdrDelay' -Value 8 -Type DWord -Force
    Set-ItemProperty -Path $k -Name 'TdrDdiDelay' -Value 8 -Type DWord -Force
    Write-Output 'GPU timeout raised to 8 s (TdrDelay, TdrDdiDelay)'
} else {
    foreach ($n in 'TdrDelay', 'TdrDdiDelay', 'TdrLevel') { Remove-ItemProperty -Path $k -Name $n -ErrorAction SilentlyContinue }
    Write-Output 'GPU timeout restored (Windows default 2 s)'
}
exit 0
