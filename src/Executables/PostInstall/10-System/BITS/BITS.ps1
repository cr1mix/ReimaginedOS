param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-Service -Name 'bits' -ErrorAction Stop).StartType } catch { $v='Demand' }; 'DET|svc_bits|' + $(if($v -eq 'Disabled'){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
    Set-Service -Name 'bits' -StartupType Disabled -Status Stopped -ErrorAction SilentlyContinue; Write-Output 'Background Intelligent Transfer Service (BITS) disabled'
} else {
    Set-Service -Name 'bits' -StartupType DemandStart -Status Stopped -ErrorAction SilentlyContinue; Write-Output 'BITS restored to demand start (manual)'
}
exit 0