param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games' -ErrorAction Stop).'Scheduling Category' } catch { $v='Medium' }; 'DET|game_tasks|' + $(if($v -eq 'High'){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
                    $p = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'
                    if (-not (Test-Path -LiteralPath $p)) { New-Item -Path $p -Force -ErrorAction SilentlyContinue | Out-Null }
                    Set-ItemProperty -Path $p -Name 'Scheduling Category' -Value 'High' -Type String -Force
                    Write-Output 'Games MMCSS task set to High scheduling'
} else {
                    $p = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'
                    if (Test-Path -LiteralPath $p) { Set-ItemProperty -Path $p -Name 'Scheduling Category' -Value 'Medium' -Type String -Force }
                    Write-Output 'Games MMCSS task reverted (Windows stock default)'
}
exit 0