param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$k = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'
$legacy = 'HKCU:\Software\Policies\Microsoft\Windows\System'
$names = @('EnableActivityFeed', 'PublishUserActivities', 'UploadUserActivities')
if ($Mode -eq 'Status') {
    try { $p = Get-ItemProperty -LiteralPath $k -ErrorAction Stop } catch { $p = $null }
    'DET|priv_activity|' + $(if ($p -and ($p.EnableActivityFeed -eq 0 -or $p.PublishUserActivities -eq 0)) { 'on' } else { 'off' })
    exit 0
}
if ($Mode -eq 'On') {
    if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force -ErrorAction SilentlyContinue | Out-Null }
    foreach ($n in $names) { Set-ItemProperty -Path $k -Name $n -Value 0 -Type DWord -Force }
    foreach ($n in $names) { Remove-ItemProperty -Path $legacy -Name $n -ErrorAction SilentlyContinue }
    Write-Output 'Activity history blocked (machine policy)'
} else {
    foreach ($n in $names) {
        Remove-ItemProperty -Path $k -Name $n -ErrorAction SilentlyContinue
        Remove-ItemProperty -Path $legacy -Name $n -ErrorAction SilentlyContinue
    }
    Write-Output 'Activity history restored (Windows default)'
}
exit 0
