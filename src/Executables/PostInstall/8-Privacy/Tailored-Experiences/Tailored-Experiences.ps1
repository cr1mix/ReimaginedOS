param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' -ErrorAction Stop).TailoredExperiencesWithDiagnosticDataEnabled } catch { $v=1 }; 'DET|priv_tailored|' + $(if($v -eq 0){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
    if (-not (Test-Path -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy')) { New-Item -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' -Force | Out-Null }; Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' -Name TailoredExperiencesWithDiagnosticDataEnabled -Value 0 -Type DWord -Force; Write-Output 'Tailored experiences off'
} else {
    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' -Name TailoredExperiencesWithDiagnosticDataEnabled -Value 1 -Type DWord -Force; Write-Output 'Tailored experiences on'
}
exit 0