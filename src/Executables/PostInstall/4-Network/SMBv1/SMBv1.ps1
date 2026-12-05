param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$lp = 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters'
if ($Mode -eq 'Status') {
    $off = $null
    try { $off = -not (Get-SmbServerConfiguration -ErrorAction Stop).EnableSMB1Protocol } catch {}
    if ($null -eq $off) { try { $off = ((Get-ItemProperty -LiteralPath $lp -Name 'SMB1' -ErrorAction Stop).SMB1 -eq 0) } catch { $off = $false } }
    'DET|net_smb1|' + $(if ($off) { 'on' } else { 'off' })
    exit 0
}
if ($Mode -eq 'On') {
    try { Set-SmbServerConfiguration -EnableSMB1Protocol $false -Force -Confirm:$false -ErrorAction Stop } catch {}
    if (-not (Test-Path -LiteralPath $lp)) { New-Item -Path $lp -Force -ErrorAction SilentlyContinue | Out-Null }
    Set-ItemProperty -Path $lp -Name 'SMB1' -Value 0 -Type DWord -Force
    Write-Output 'SMBv1 server protocol disabled'
} else {
    Remove-ItemProperty -Path $lp -Name 'SMB1' -ErrorAction SilentlyContinue
    Write-Output 'SMBv1 override removed (Windows default: SMBv1 stays off unless the SMB1 optional feature is installed)'
}
exit 0
