param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'
$exp = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer'
$app = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppHost'
$ifeo = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\smartscreen.exe'
if ($Mode -eq 'Status') {
    try { $v = (Get-ItemProperty -LiteralPath $pol -Name 'EnableSmartScreen' -ErrorAction Stop).EnableSmartScreen } catch { $v = $null }
    try { $dbg = [string](Get-ItemProperty -LiteralPath $ifeo -Name 'Debugger' -ErrorAction Stop).Debugger } catch { $dbg = '' }
    'DET|smartscreen|' + $(if ($v -eq 0 -or $dbg -match 'taskkill') { 'off' } else { 'on' })
    exit 0
}
if ($Mode -eq 'On') {
    foreach ($n in 'EnableSmartScreen', 'ShellSmartScreenLevel') { Remove-ItemProperty -Path $pol -Name $n -ErrorAction SilentlyContinue }
    Remove-ItemProperty -Path $exp -Name 'SmartScreenEnabled' -ErrorAction SilentlyContinue
    foreach ($n in 'Enabled', 'PreventOverride') { Remove-ItemProperty -Path $app -Name $n -ErrorAction SilentlyContinue }
    try { if ([string](Get-ItemProperty -LiteralPath $ifeo -Name 'Debugger' -ErrorAction Stop).Debugger -match 'taskkill') { Remove-ItemProperty -Path $ifeo -Name 'Debugger' -ErrorAction SilentlyContinue } } catch {}
    Write-Output 'SmartScreen restored (Windows default; needs Defender, reboot to apply)'
} else {
    if (-not (Test-Path -LiteralPath $pol)) { New-Item -Path $pol -Force | Out-Null }
    Set-ItemProperty -Path $pol -Name 'EnableSmartScreen' -Value 0 -Type DWord -Force
    Set-ItemProperty -Path $pol -Name 'ShellSmartScreenLevel' -Value 'Warn' -Type String -Force
    Set-ItemProperty -Path $exp -Name 'SmartScreenEnabled' -Value 'Off' -Type String -Force
    if (-not (Test-Path -LiteralPath $app)) { New-Item -Path $app -Force | Out-Null }
    Set-ItemProperty -Path $app -Name 'Enabled' -Value 0 -Type DWord -Force
    Set-ItemProperty -Path $app -Name 'PreventOverride' -Value 0 -Type DWord -Force
    Write-Output 'SmartScreen disabled'
}
exit 0
