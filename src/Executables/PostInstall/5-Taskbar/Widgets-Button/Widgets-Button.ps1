param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$dsh = 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh'
$feeds = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Feeds'
$pm = 'HKLM:\SOFTWARE\Microsoft\PolicyManager\default\NewsAndInterests\AllowNewsAndInterests'
if ($Mode -eq 'Status') {
    try { $d = (Get-ItemProperty -LiteralPath $dsh -Name 'AllowNewsAndInterests' -ErrorAction Stop).AllowNewsAndInterests } catch { $d = $null }
    try { $v = (Get-ItemProperty -LiteralPath $adv -Name 'TaskbarDa' -ErrorAction Stop).TaskbarDa } catch { $v = 1 }
    'DET|v_widgets|' + $(if ($d -eq 0 -or $v -eq 0) { 'off' } else { 'on' })
    exit 0
}
if ($Mode -eq 'On') {
    Remove-ItemProperty -Path $dsh -Name 'AllowNewsAndInterests' -Force -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path $feeds -Name 'EnableFeeds' -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $pm) { Set-ItemProperty -Path $pm -Name 'value' -Value 1 -Type DWord -Force }
    Set-ItemProperty -Path $adv -Name 'TaskbarDa' -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue; Start-Sleep -Milliseconds 500; $w = 0; while (-not (Get-Process explorer -ErrorAction SilentlyContinue) -and $w -lt 24) { Start-Sleep -Milliseconds 250; $w++ }; if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process "$env:SystemRoot\explorer.exe" }; Start-Sleep -Seconds 2
    Write-Output 'Widgets button and board shown'
} else {
    foreach ($k in $dsh, $feeds) { if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force | Out-Null } }
    Set-ItemProperty -Path $dsh -Name 'AllowNewsAndInterests' -Value 0 -Type DWord -Force
    Set-ItemProperty -Path $feeds -Name 'EnableFeeds' -Value 0 -Type DWord -Force
    if (Test-Path -LiteralPath $pm) { Set-ItemProperty -Path $pm -Name 'value' -Value 0 -Type DWord -Force }
    $hives = @(Get-ChildItem 'Registry::HKEY_USERS' -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^S-1-5-21-[\d-]+$' })
    foreach ($h in $hives) {
        $p = 'Registry::HKEY_USERS\' + $h.PSChildName + '\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
        if (-not (Test-Path -LiteralPath $p)) { New-Item -Path $p -Force | Out-Null }
        Set-ItemProperty -Path $p -Name 'TaskbarDa' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
    }
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue; Start-Sleep -Milliseconds 500; $w = 0; while (-not (Get-Process explorer -ErrorAction SilentlyContinue) -and $w -lt 24) { Start-Sleep -Milliseconds 250; $w++ }; if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process "$env:SystemRoot\explorer.exe" }; Start-Sleep -Seconds 2
    Write-Output 'Widgets button and board hidden (playbook default)'
}
exit 0
