if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$ErrorActionPreference = 'SilentlyContinue'
            $key='HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl'
            Set-ItemProperty -Path $key -Name Win32PrioritySeparation -Value 2 -Type DWord -Force
            $mm='HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
            Set-ItemProperty -Path $mm -Name SystemResponsiveness -Value 20 -Type DWord -Force
            Write-Output 'Balanced preset applied (Windows client quantum, SystemResponsiveness 20) - reboot recommended'
