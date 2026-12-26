param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -ErrorAction Stop).TaskbarAl } catch { $v=1 }; 'DET|v_taskbar|' + $(if($v -eq 1){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
                    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name TaskbarAl -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue
                    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue; Start-Sleep -Milliseconds 500; $w = 0; while (-not (Get-Process explorer -ErrorAction SilentlyContinue) -and $w -lt 24) { Start-Sleep -Milliseconds 250; $w++ }; if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process "$env:SystemRoot\explorer.exe" }; Start-Sleep -Seconds 2
                    Write-Output 'Taskbar centered (explorer restarted)'
} else {
                    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name TaskbarAl -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
                    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue; Start-Sleep -Milliseconds 500; $w = 0; while (-not (Get-Process explorer -ErrorAction SilentlyContinue) -and $w -lt 24) { Start-Sleep -Milliseconds 250; $w++ }; if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process "$env:SystemRoot\explorer.exe" }; Start-Sleep -Seconds 2
                    Write-Output 'Taskbar left aligned (explorer restarted)'
}
exit 0