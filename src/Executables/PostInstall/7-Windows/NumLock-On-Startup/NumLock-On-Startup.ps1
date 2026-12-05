param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$user = 'HKCU:\Control Panel\Keyboard'
$logon = 'Registry::HKEY_USERS\.DEFAULT\Control Panel\Keyboard'
if ($Mode -eq 'Status') {
    try { $v = [string](Get-ItemProperty $user -ErrorAction Stop).InitialKeyboardIndicators } catch { $v = '0' }
    [long]$n = 0; $null = [long]::TryParse($v, [ref]$n)
    'DET|v_numlock|' + $(if (($n -band 2) -eq 2) { 'on' } else { 'off' })
    exit 0
}
if ($Mode -eq 'On') {
    foreach ($p in @($user, $logon)) { if (-not (Test-Path $p)) { New-Item -Path $p -Force | Out-Null }; Set-ItemProperty -Path $p -Name InitialKeyboardIndicators -Value '2' -Type String -Force }
    Write-Output 'Num Lock on at sign-in and on the sign-in screen (next sign-in)'
} else {
    foreach ($p in @($user, $logon)) { if (-not (Test-Path $p)) { New-Item -Path $p -Force | Out-Null }; Set-ItemProperty -Path $p -Name InitialKeyboardIndicators -Value '0' -Type String -Force }
    Write-Output 'Num Lock at sign-in restored (Windows default)'
}
exit 0
