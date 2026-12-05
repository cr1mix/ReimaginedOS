param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -ErrorAction Stop).TaskbarMn } catch { $v=1 }; 'DET|v_chat|' + $(if($v -ne 0){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
                    Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'TaskbarMn' -ErrorAction SilentlyContinue
                    Write-Output 'Chat (Teams) button shown'
} else {
                    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'TaskbarMn' -Value 0 -Type DWord -Force
                    Write-Output 'Chat (Teams) button hidden (playbook default)'
}
exit 0