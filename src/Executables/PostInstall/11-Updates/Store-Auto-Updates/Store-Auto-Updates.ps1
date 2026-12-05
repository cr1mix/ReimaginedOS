param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$pol = 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsStore'
$wu = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsStore\WindowsUpdate'
$legacy = 'HKCU:\Software\Policies\Microsoft\WindowsStore'
if ($Mode -eq 'Status') {
    try { $v = (Get-ItemProperty -LiteralPath $pol -Name 'AutoDownload' -ErrorAction Stop).AutoDownload } catch { $v = $null }
    'DET|wu_store|' + $(if ($v -eq 2) { 'off' } else { 'on' })
    exit 0
}
if ($Mode -eq 'On') {
    Remove-ItemProperty -Path $pol -Name 'AutoDownload' -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path $wu -Name 'AutoDownload' -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path $legacy -Name 'AutoDownload' -ErrorAction SilentlyContinue
    Write-Output 'Microsoft Store auto-updates restored (Windows default)'
} else {
    if (-not (Test-Path -LiteralPath $pol)) { New-Item -Path $pol -Force -ErrorAction SilentlyContinue | Out-Null }
    Set-ItemProperty -Path $pol -Name 'AutoDownload' -Value 2 -Type DWord -Force
    Remove-ItemProperty -Path $legacy -Name 'AutoDownload' -ErrorAction SilentlyContinue
    Write-Output 'Microsoft Store auto-updates off (update apps manually in the Store, playbook default)'
}
exit 0
