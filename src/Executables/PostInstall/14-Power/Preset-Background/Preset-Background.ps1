if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$ErrorActionPreference = 'SilentlyContinue'
            $key='HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl'
            Set-ItemProperty -Path $key -Name Win32PrioritySeparation -Value 24 -Type DWord -Force
            $mm='HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
            Set-ItemProperty -Path $mm -Name SystemResponsiveness -Value 70 -Type DWord -Force
            Write-Output 'Background preset applied (Win32PrioritySeparation 0x18 = Background services, SystemResponsiveness 70) - reboot recommended'
