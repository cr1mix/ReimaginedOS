if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$ErrorActionPreference = 'SilentlyContinue'
            $key='HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl'
            if (-not (Test-Path -LiteralPath $key)) { New-Item -Path $key -Force -ErrorAction SilentlyContinue | Out-Null }
            Set-ItemProperty -Path $key -Name Win32PrioritySeparation -Value 38 -Type DWord -Force
            $mm='HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
            Set-ItemProperty -Path $mm -Name SystemResponsiveness -Value 10 -Type DWord -Force
            $t='HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'
            if (-not (Test-Path -LiteralPath $t)) { New-Item -Path $t -Force -ErrorAction SilentlyContinue | Out-Null }
            Set-ItemProperty -Path $t -Name 'Scheduling Category' -Value 'High' -Force
            Write-Output 'Gaming preset applied (SystemResponsiveness 10, MMCSS Games High; Win32PrioritySeparation 0x26 = same quantum as the client default) - reboot recommended'
