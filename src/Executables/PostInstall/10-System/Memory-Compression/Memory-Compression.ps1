param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-MMAgent).MemoryCompression } catch { $v=$true }; 'DET|proc_memcomp|' + $(if($v){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
    Enable-MMAgent -MemoryCompression; Write-Output 'Memory compression enabled'
} else {
    Disable-MMAgent -MemoryCompression; Write-Output 'Memory compression disabled'
}
exit 0