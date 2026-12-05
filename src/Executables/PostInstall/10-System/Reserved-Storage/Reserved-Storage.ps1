param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $s=(Get-WindowsReservedStorageState -ErrorAction Stop).State } catch { $s='' }; 'DET|sys_reserved|' + $(if($s -eq 'Disabled'){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
    DISM.exe /Online /Set-ReservedStorageState /State:Disabled 2>&1 | Out-Null; Write-Output 'Reserved storage disabled (frees ~7 GB)'
} else {
    DISM.exe /Online /Set-ReservedStorageState /State:Enabled 2>&1 | Out-Null; Write-Output 'Reserved storage enabled (Windows default)'
}
exit 0