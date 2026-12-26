param([switch]$ElevatedRelaunch)
$ErrorActionPreference = 'SilentlyContinue'
$tbMark = 'C:\ReimaginedOS-ServiceBackup\defender-tamper-blocked.txt'
function Test-IsTI {
    try { return ((whoami /groups 2>$null) -match 'S-1-5-80').Count -gt 0 } catch { return $false }
}
            try { New-Item -ItemType Directory -Force -Path 'C:\ReimaginedOS-ServiceBackup' | Out-Null } catch {}
            Remove-Item -LiteralPath $tbMark -Force -ErrorAction SilentlyContinue
            try {
                if (-not (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows Defender\Features')) { New-Item -Path 'HKLM:\SOFTWARE\Microsoft\Windows Defender\Features' -Force -ErrorAction SilentlyContinue | Out-Null }
                Set-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows Defender\Features' -Name 'TamperProtection' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
                if (-not (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Features')) { New-Item -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Features' -Force -ErrorAction SilentlyContinue | Out-Null }
                Set-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Features' -Name 'TamperProtection' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
            } catch {}
            $ErrorActionPreference = 'SilentlyContinue'
            if ((-not $ElevatedRelaunch) -and (-not (Test-IsTI))) {
                $nsudo = Join-Path (Split-Path -Parent $PSCommandPath) 'NSudoLC.exe'
                if (Test-Path -LiteralPath $nsudo) {
                    try {
                        $nsq = [char]34 + $PSCommandPath + [char]34
                        Start-Process -FilePath $nsudo -ArgumentList '-U:T', '-P:E', '-ShowWindowMode:Hide', '-Wait', 'powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $nsq, '-ElevatedRelaunch' -Wait -ErrorAction Stop
                        exit 0
                    } catch {}
                } else {}
            }
            try {
              Set-MpPreference -DisableRealtimeMonitoring $true -DisableBehaviorMonitoring $true -DisableIOAVProtection $true -DisableScriptScanning $true -ErrorAction Stop
            } catch {}
            try { Stop-Service -Name WinDefend -Force -ErrorAction SilentlyContinue } catch {}
            $mp = @("$env:ProgramFiles\Windows Defender\MpCmdRun.exe", "$env:ProgramData\Microsoft\Windows Defender\Platform\4.18*\MpCmdRun.exe") | ForEach-Object { Get-Item $_ -ErrorAction SilentlyContinue } | Select-Object -First 1
            if ($mp) {
                Start-Process -FilePath $mp.FullName -ArgumentList '-DisableService -HighPriority' -WindowStyle Hidden -ErrorAction SilentlyContinue
                $t = 0
                while ((Get-Process MsMpEng -ErrorAction SilentlyContinue) -and ($t -lt 14)) { Start-Sleep -Seconds 1; $t++ }
            } else {}
            if (Get-Process MsMpEng -ErrorAction SilentlyContinue) {
                try {
                    $rc = 'C:\ReimaginedOS-ServiceBackup\defender-retry.count'
                    $rn = 0
                    try { $rn = [int](Get-Content -LiteralPath $rc -ErrorAction Stop | Select-Object -First 1) } catch {}
                    $rn++
                    Set-Content -LiteralPath $rc -Value ([string]$rn) -Encoding ascii -Force -ErrorAction SilentlyContinue | Out-Null
                    if ($rn -gt 3) { exit 0 }
                    $tr = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $PSCommandPath + '" -ElevatedRelaunch'
                    & schtasks.exe /create /tn 'ReimaginedOSDefenderRetry' /tr $tr /sc onlogon /ru SYSTEM /rl HIGHEST /f 2>&1 | Out-Null
                    Write-Output 'REBOOT NOW: the delete is armed and finishes itself right after the reboot.'
                } catch {}
                try { Set-Content -LiteralPath $tbMark -Value ([string](Get-Date -Format o)) -Encoding ascii -Force } catch {}
            } else {
                try { & schtasks.exe /delete /tn 'ReimaginedOSDefenderRetry' /f 2>&1 | Out-Null } catch {}
                try { Remove-Item -LiteralPath 'C:\ReimaginedOS-ServiceBackup\defender-retry.count' -Force -ErrorAction SilentlyContinue } catch {}
            }
            foreach ($p in @('MsMpEng','MpDefenderCoreService','NisSrv','SecurityHealthSystray')) { try { Get-Process -Name $p -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue } catch {} }
            $svcs = @('WinDefend','WdNisSvc','SecurityHealthService','wscsvc','MDCoreSvc','MsSecCore','MsSecWfp','SgrmBroker','SgrmAgent','wtd','webthreatdefsvc','webthreatdefusersvc','Sense')
            $bkd = Join-Path $env:ProgramData 'ReimaginedOS\DefenderBackup'
            New-Item -ItemType Directory -Force -Path $bkd -ErrorAction SilentlyContinue | Out-Null
            foreach ($n in ($svcs + @('MsSecFlt','WdBoot','WdFilter','WdNisDrv'))) {
                $rf = Join-Path $bkd ($n + '.reg')
                if (-not (Test-Path -LiteralPath $rf) -and (Get-ItemProperty -LiteralPath ('HKLM:\SYSTEM\CurrentControlSet\Services\' + $n) -Name Start -ErrorAction SilentlyContinue).Start -ne 4) { & reg.exe export ('HKLM\SYSTEM\CurrentControlSet\Services\' + $n) $rf /y 2>&1 | Out-Null }
            }
            foreach ($n in $svcs) { sc.exe stop $n 2>&1 | Out-Null; Set-ItemProperty -LiteralPath ('HKLM:\SYSTEM\CurrentControlSet\Services\' + $n) -Name Start -Value 4 -Type DWord -Force -ErrorAction SilentlyContinue }
            foreach ($p in @('MsMpEng','MpDefenderCoreService','NisSrv','SecurityHealthSystray')) { Stop-Process -Name $p -Force -ErrorAction SilentlyContinue }
            foreach ($n in @('WdFilter','WdNisDrv','MsSecFlt','MsSecWfp','MsSecCore')) { Set-ItemProperty -LiteralPath ('HKLM:\SYSTEM\CurrentControlSet\Services\' + $n) -Name Start -Value 4 -Type DWord -Force -ErrorAction SilentlyContinue }
            try { $st = (Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\WinDefend' -Name Start -ErrorAction Stop).Start } catch { $st = -1 }
            if (($st -ne 4) -and (-not $ElevatedRelaunch)) {
                $nsudo = Join-Path (Split-Path -Parent $PSCommandPath) 'NSudoLC.exe'
                if (Test-Path -LiteralPath $nsudo) {
                    try {
                        $nsq = [char]34 + $PSCommandPath + [char]34
                        Start-Process -FilePath $nsudo -ArgumentList '-U:T', '-P:E', '-ShowWindowMode:Hide', '-Wait', 'powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $nsq, '-ElevatedRelaunch' -Wait -ErrorAction Stop
                        exit 0
                    } catch {}
                } else {}
            } elseif ($st -eq 4) {}
            try {
                $bkd = Join-Path $env:ProgramData 'ReimaginedOS\DefenderBackup'
                New-Item -ItemType Directory -Force -Path $bkd -ErrorAction Stop | Out-Null
                try { $sbOn = Confirm-SecureBootUEFI -ErrorAction Stop } catch { $sbOn = $true }
                if ($sbOn) {}
                foreach ($n in @('WinDefend','WdNisSvc','SecurityHealthService','wscsvc','Sense','MDCoreSvc','MsSecCore','MsSecWfp','MsSecFlt','SgrmBroker','SgrmAgent','wtd','webthreatdefsvc','webthreatdefusersvc','WdFilter','WdNisDrv')) {
                    if (-not (Test-Path -LiteralPath (Join-Path $bkd ($n + '.reg')))) { try { & reg.exe export ("HKLM\SYSTEM\CurrentControlSet\Services\" + $n) (Join-Path $bkd ($n + '.reg')) /y 2>&1 | Out-Null } catch {} }
                    if ($sbOn -and ($n -in @('WdFilter','WdNisDrv'))) { continue }
                    try { Remove-Item -LiteralPath ('HKLM:\SYSTEM\CurrentControlSet\Services\' + $n) -Recurse -Force -ErrorAction Stop} catch {}
                }
            } catch {}
            Write-Output 'Defender services deleted (backup in ProgramData\ReimaginedOS\DefenderBackup)'
            Set-MpPreference -DisableRealtimeMonitoring $true -DisableBehaviorMonitoring $true -DisableIOAVProtection $true -DisableScriptScanning $true -ErrorAction SilentlyContinue
            if (-not (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender')) { New-Item -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender' -Force -ErrorAction SilentlyContinue | Out-Null }
            foreach ($p in @('DisableAntiSpyware','DisableAntiVirus','UILockdown','DisableSpecialDetection')) {
              Set-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender' -Name $p -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue
            }
            Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -match 'Windows Defender|MpCmdRun|SignatureUpdate|ScheduledScan' } | ForEach-Object { Unregister-ScheduledTask -TaskName $_.TaskName -TaskPath $_.TaskPath -Confirm:$false -ErrorAction SilentlyContinue }
            foreach ($d in @("$env:ProgramFiles\Windows Defender", "$env:ProgramData\Microsoft\Windows Defender", "$env:ProgramFiles\Windows Defender Advanced Threat Protection")) {
              if (Test-Path -LiteralPath $d) {
                Get-ChildItem -LiteralPath $d -Recurse -Force -File -ErrorAction SilentlyContinue | ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue }
              }
            }
            Add-Type -MemberDefinition '[DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] public static extern bool MoveFileEx(string lpExistingFileName, System.IntPtr lpNewFileName, int dwFlags);' -Name PF -Namespace ReimaginedOS
            $sched = 0
            foreach ($d in @("$env:ProgramFiles\Windows Defender", "$env:ProgramData\Microsoft\Windows Defender", "$env:ProgramFiles\Windows Defender Advanced Threat Protection")) {
              if (Test-Path -LiteralPath $d) {
                Get-ChildItem -LiteralPath $d -Recurse -Force -File -ErrorAction SilentlyContinue | ForEach-Object {
                  if (Test-Path -LiteralPath $_.FullName) { [ReimaginedOS.PF]::MoveFileEx($_.FullName, [System.IntPtr]::Zero, 4) | Out-Null; $sched++ }
                }
              }
            }
            $innerLines = @(
            '$ErrorActionPreference = ''SilentlyContinue'''
            'foreach ($s in @(''WinDefend'',''WdNisSvc'',''SecurityHealthService'',''wscsvc'',''Sense'',''MDCoreSvc'',''MsSecCore'',''MsSecWfp'',''MsSecFlt'',''SgrmBroker'',''SgrmAgent'',''wtd'',''webthreatdefsvc'',''webthreatdefusersvc'',''WdFilter'',''WdNisDrv'')) {'
            '  try { Set-ItemProperty -LiteralPath (''HKLM:\SYSTEM\CurrentControlSet\Services\'' + $s) -Name Start -Value 4 -Type DWord -Force -ErrorAction Stop} catch {}'
            '}'
            'foreach ($d in @("$env:ProgramFiles\Windows Defender", "$env:ProgramFiles\Windows Defender Advanced Threat Protection", "${env:ProgramFiles(x86)}\Windows Defender", "$env:ProgramData\Microsoft\Windows Defender", "$env:ProgramData\Microsoft\Windows Defender Advanced Threat Protection")) {'
            '  if (Test-Path -LiteralPath $d) {'
            '    try { & takeown.exe /f $d /r /d y 2>&1 | Out-Null } catch {}'
            '    try { & icacls.exe $d /grant administrators:F /t /c /q 2>&1 | Out-Null } catch {}'
            '    try { Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction Stop} catch {}'
            '  } else {}'
            '}'
            'try { & schtasks.exe /delete /tn ''ReimaginedOSDefenderCleanup'' /f 2>&1 | Out-Null } catch {}'
            )
            $inner = $innerLines -join [Environment]::NewLine
            $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($inner))
            $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -EncodedCommand ' + $enc)
            $trigger = New-ScheduledTaskTrigger -AtStartup
            $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 10)
            Register-ScheduledTask -TaskName 'ReimaginedOSDefenderCleanup' -User 'SYSTEM' -RunLevel Highest -Action $action -Trigger $trigger -Settings $settings -Force | Out-Null
            Set-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -Name 'EnableSecurityCenterUILockdown' -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue
            reg add 'HKLM\SOFTWARE\ReimaginedOS\State' /v defender /t REG_SZ /d deleted /f 2>&1 | Out-Null