if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$ErrorActionPreference = 'SilentlyContinue'
        $start = @(
          @{n='WinDefend';t=2}, @{n='SecurityHealthService';t=2}, @{n='SecurityHealthSystray';t=2}, @{n='wscsvc';t=2},
          @{n='WdNisSvc';t=3}, @{n='Sense';t=3}, @{n='MDCoreSvc';t=3}, @{n='MsSecCore';t=2},
          @{n='SgrmBroker';t=2}, @{n='SgrmAgent';t=3}, @{n='wtd';t=2}, @{n='webthreatdefusersvc';t=2}, @{n='webthreatdefsvc';t=2},
          @{n='WdFilter';t=0}, @{n='WdBoot';t=0}, @{n='MsSecWfp';t=0}, @{n='MsSecFlt';t=2}
        )
        $kw = @{ 0 = 'boot'; 1 = 'system'; 2 = 'auto'; 3 = 'demand'; 4 = 'disabled' }
        foreach ($s in $start) { sc.exe config $s.n start= $kw[$s.t] *>$null }
        Start-Service WinDefend -ErrorAction SilentlyContinue
        Start-Service SecurityHealthService -ErrorAction SilentlyContinue
        Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' -Name 'EnableSmartScreen' -ErrorAction SilentlyContinue
        Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' -Name 'ShellSmartScreenLevel' -ErrorAction SilentlyContinue
        Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppHost' -Name 'Enabled' -ErrorAction SilentlyContinue
        Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppHost' -Name 'PreventOverride' -ErrorAction SilentlyContinue
        Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -Name 'EnableSecurityCenterUILockdown' -ErrorAction SilentlyContinue
        Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender' -Name 'UILockdown' -ErrorAction SilentlyContinue
        Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender' -Name 'DisableAntiSpyware' -ErrorAction SilentlyContinue
        Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender' -Name 'DisableAntiVirus' -ErrorAction SilentlyContinue
        reg add 'HKLM\SOFTWARE\ReimaginedOS\State' /v defender /t REG_SZ /d on /f *>$null
        Write-Output 'Defender services and policy restored - reboot recommended, then open Windows Security'
