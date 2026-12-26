param([Parameter(Mandatory)][ValidateSet('Create', 'Open', 'Disable')][string]$Action)
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
$ErrorActionPreference = 'Stop'
$drive = "$env:SystemDrive\"
try {
    switch ($Action) {
        'Create' {
            Enable-ComputerRestore -Drive $drive
            & vssadmin.exe Resize ShadowStorage /For=$env:SystemDrive /On=$env:SystemDrive /MaxSize=5% | Out-Null
            $k = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
            $before = (Get-ComputerRestorePoint | Measure-Object SequenceNumber -Maximum).Maximum
            $old = (Get-ItemProperty $k).SystemRestorePointCreationFrequency
            Set-ItemProperty $k -Name SystemRestorePointCreationFrequency -Value 0 -Type DWord
            try { Checkpoint-Computer -Description "ReimaginedOS ToolBox $(Get-Date -Format 'yyyy-MM-dd HH:mm')" -RestorePointType MODIFY_SETTINGS -WarningAction SilentlyContinue }
            finally { if ($null -eq $old) { Remove-ItemProperty $k -Name SystemRestorePointCreationFrequency } else { Set-ItemProperty $k -Name SystemRestorePointCreationFrequency -Value $old -Type DWord } }
            $last = Get-ComputerRestorePoint | Sort-Object SequenceNumber | Select-Object -Last 1
            if (-not $last -or $last.SequenceNumber -le $before) { throw 'Windows did not create a new restore point. Check the date and time, then try again.' }
            Write-Output "restore point created: $($last.Description)"
        }
        'Open' { Start-Process "$env:windir\System32\rstrui.exe"; Write-Output 'System Restore opened' }
        'Disable' {
            Disable-ComputerRestore -Drive $drive
            & vssadmin.exe Delete Shadows /For=$env:SystemDrive /Quiet | Out-Null
            Write-Output 'System Restore turned off, restore points deleted'
        }
    }
} catch { Write-Output "Restore Point $Action FAILED: $($_.Exception.Message)"; exit 1 }
exit 0
