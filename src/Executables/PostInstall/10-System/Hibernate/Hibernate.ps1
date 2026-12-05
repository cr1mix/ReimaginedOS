param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    $pk = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -ErrorAction SilentlyContinue
    $he = $pk.HibernateEnabled; if ($null -eq $he) { $he = $pk.HibernateEnabledDefault }
    'DET|hibernate|' + $(if ($null -eq $he) {'unknown'} elseif ($he -eq 1) {'on'} else {'off'})
    exit 0
}
if ($Mode -eq 'On') {
    powercfg /hibernate on; Write-Output 'Hibernate enabled'
} else {
    powercfg /hibernate off; Write-Output 'Hibernate disabled'
}
exit 0