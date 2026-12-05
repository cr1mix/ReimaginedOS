param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel' -ErrorAction Stop).'{20D04FE0-3AEA-1069-A2D8-08002B30309D}' } catch { $v=1 }; 'DET|v_desktop_pc|' + $(if($v -eq 0){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
                    $k = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel'
                    if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force -ErrorAction SilentlyContinue | Out-Null }
                    Set-ItemProperty -Path $k -Name '{20D04FE0-3AEA-1069-A2D8-08002B30309D}' -Value 0 -Type DWord -Force
                    Write-Output 'This PC shown on desktop'
} else {
                    $k = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel'
                    if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force -ErrorAction SilentlyContinue | Out-Null }
                    Set-ItemProperty -Path $k -Name '{20D04FE0-3AEA-1069-A2D8-08002B30309D}' -Value 1 -Type DWord -Force
                    Write-Output 'This PC hidden from desktop'
}
exit 0