param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' -ErrorAction Stop).AllowTelemetry } catch { $v=$null }; 'DET|telemetry_policy|' + $(if($v -eq 0){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
                    foreach ($p in @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection','HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection','HKCU:\SOFTWARE\Policies\Microsoft\Windows\DataCollection')) {
                      if (-not (Test-Path -LiteralPath $p)) { New-Item -Path $p -Force -ErrorAction SilentlyContinue | Out-Null }
                      Set-ItemProperty -Path $p -Name 'AllowTelemetry' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
                    }
                    foreach ($al in @('HKLM:\SYSTEM\CurrentControlSet\Control\WMI\Autologger\AutoLogger-Diagtrack-Listener')) {
                      if (Test-Path $al) { Set-ItemProperty -Path $al -Name 'Start' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue }
                    }
                    Write-Output 'Telemetry blocked (AllowTelemetry=0 + DiagTrack autologger off) - reboot required'
} else {
                    foreach ($p in @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection','HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection','HKCU:\SOFTWARE\Policies\Microsoft\Windows\DataCollection')) {
                      Remove-ItemProperty -Path $p -Name 'AllowTelemetry' -ErrorAction SilentlyContinue
                    }
                    foreach ($al in @('HKLM:\SYSTEM\CurrentControlSet\Control\WMI\Autologger\AutoLogger-Diagtrack-Listener')) {
                      if (Test-Path $al) { Set-ItemProperty -Path $al -Name 'Start' -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue }
                    }
                    Write-Output 'Telemetry policy removed (Windows default)'
}
exit 0