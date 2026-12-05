param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $e=Test-Path 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32' } catch { $e=$false }; 'DET|classic_menu|' + $(if($e){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
    New-Item -Path 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32' -Force -Value '' -ErrorAction SilentlyContinue | Out-Null; Write-Output 'Classic context menu enabled (playbook default, restart explorer)'
} else {
    Remove-Item -Path 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}' -Recurse -Force -ErrorAction SilentlyContinue; Write-Output 'Default context menu restored'
}
exit 0