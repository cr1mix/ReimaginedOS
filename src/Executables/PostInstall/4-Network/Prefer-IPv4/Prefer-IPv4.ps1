param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$k = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters'
$bit = 0x20
try { $cur = [int](Get-ItemProperty -LiteralPath $k -Name 'DisabledComponents' -ErrorAction Stop).DisabledComponents; $has = $true } catch { $cur = 0; $has = $false }
if ($Mode -eq 'Status') {
    'DET|net_prefv4|' + $(if ($has -and (($cur -band $bit) -ne 0)) { 'on' } else { 'off' })
    exit 0
}
if ($Mode -eq 'On') {
    Set-ItemProperty -Path $k -Name 'DisabledComponents' -Value ($cur -bor $bit) -Type DWord -Force
    Write-Output 'IPv4 preferred over IPv6 (reboot required)'
} else {
    $new = $cur -band (-bnot $bit)
    if ($new -eq 0) { Remove-ItemProperty -Path $k -Name 'DisabledComponents' -ErrorAction SilentlyContinue }
    else { Set-ItemProperty -Path $k -Name 'DisabledComponents' -Value $new -Type DWord -Force }
    Write-Output 'IPv6 preference restored (Windows default, reboot required)'
}
exit 0
