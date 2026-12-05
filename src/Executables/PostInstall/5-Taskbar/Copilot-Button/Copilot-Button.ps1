param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -ErrorAction Stop).ShowCopilotButton } catch { $v=0 }; 'DET|v_copilot|' + $(if($v -eq 1){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
                    $p = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
                    if (-not (Test-Path -LiteralPath $p)) { New-Item -Path $p -Force -ErrorAction SilentlyContinue | Out-Null }
                    Set-ItemProperty -Path $p -Name ShowCopilotButton -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue
                    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
                    Write-Output 'Copilot button shown'
} else {
                    $p = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
                    if (-not (Test-Path -LiteralPath $p)) { New-Item -Path $p -Force -ErrorAction SilentlyContinue | Out-Null }
                    Set-ItemProperty -Path $p -Name ShowCopilotButton -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
                    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
                    Write-Output 'Copilot button hidden'
}
exit 0