if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$ErrorActionPreference = 'SilentlyContinue'
            $svcs = @('WinDefend','WdNisSvc','MDCoreSvc','SgrmBroker','webthreatdefsvc','webthreatdefusersvc')
            foreach ($n in $svcs) { Stop-Service $n -Force -ErrorAction SilentlyContinue; sc.exe config $n start= disabled *>$null }
            Set-MpPreference -DisableRealtimeMonitoring $true -DisableBehaviorMonitoring $true -DisableIOAVProtection $true -DisableScriptScanning $true -ErrorAction SilentlyContinue
            if (-not (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender')) { New-Item -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender' -Force -ErrorAction SilentlyContinue | Out-Null }
            foreach ($v in @('DisableRealtimeMonitoring','DisableAntiSpyware','DisableAntiVirus','UILockdown')) {
              Set-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender' -Name $v -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue
            }
            reg add 'HKLM\SOFTWARE\ReimaginedOS\State' /v defender /t REG_SZ /d disabled /f *>$null
            Write-Output 'Defender OFF - real-time, services and policies disabled (re-enable with Keep Defender)'
