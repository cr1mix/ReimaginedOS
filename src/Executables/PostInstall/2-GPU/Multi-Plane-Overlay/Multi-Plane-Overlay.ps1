param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm' -ErrorAction Stop).OverlayTestMode } catch { $v=$null }; 'DET|gpu_mpo|' + $(if($v -eq 5){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
                    $d = 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm'
                    if (-not (Test-Path -LiteralPath $d)) { New-Item -Path $d -Force -ErrorAction SilentlyContinue | Out-Null }
                    Set-ItemProperty -Path $d -Name 'OverlayTestMode' -Value 5 -Type DWord -Force
                    Write-Output 'Multi-plane overlay (MPO) disabled - reboot required'
} else {
                    Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm' -Name 'OverlayTestMode' -ErrorAction SilentlyContinue
                    Write-Output 'MPO reverted to Windows default - reboot required'
}
exit 0