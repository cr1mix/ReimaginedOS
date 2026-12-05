param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization'
$cfg = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config'
if ($Mode -eq 'Status') {
    try { $m = (Get-ItemProperty -LiteralPath $pol -Name 'DODownloadMode' -ErrorAction Stop).DODownloadMode } catch { $m = $null }
    if ($null -eq $m) { try { $m = (Get-ItemProperty -LiteralPath $cfg -Name 'DODownloadMode' -ErrorAction Stop).DODownloadMode } catch { $m = 1 } }
    'DET|delivery_opt|' + $(if ($m -in 1, 2, 3) { 'on' } else { 'off' })
    exit 0
}
if ($Mode -eq 'On') {
    Remove-ItemProperty -Path $pol -Name 'DODownloadMode' -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path $cfg -Name 'DODownloadMode' -ErrorAction SilentlyContinue
    Write-Output 'Delivery Optimization P2P on, local network only (Windows default)'
} else {
    if (-not (Test-Path -LiteralPath $pol)) { New-Item -Path $pol -Force | Out-Null }
    Set-ItemProperty -Path $pol -Name 'DODownloadMode' -Value 0 -Type DWord -Force
    Write-Output 'Delivery Optimization P2P off, Microsoft servers only (playbook default)'
}
exit 0
