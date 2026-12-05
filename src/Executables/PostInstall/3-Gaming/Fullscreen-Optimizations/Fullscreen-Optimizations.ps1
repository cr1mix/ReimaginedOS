param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $g=Get-ItemProperty 'HKCU:\System\GameConfigStore' -ErrorAction Stop; $v=($g.GameDVR_HonorUserFSEBehaviorMode -eq 1 -or $g.GameDVR_DXGIHonorFSEWindowsCompatible -eq 1) } catch { $v=$false }; 'DET|game_fso|' + $(if($v){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
                    $k = 'HKCU:\System\GameConfigStore'
                    Set-ItemProperty -Path $k -Name 'GameDVR_FSEBehaviorMode' -Value 2 -Type DWord -Force
                    Set-ItemProperty -Path $k -Name 'GameDVR_HonorUserFSEBehaviorMode' -Value 1 -Type DWord -Force
                    Set-ItemProperty -Path $k -Name 'GameDVR_DXGIHonorFSEWindowsCompatible' -Value 1 -Type DWord -Force
                    Set-ItemProperty -Path $k -Name 'GameDVR_EFSEFeatureFlags' -Value 0 -Type DWord -Force
                    Write-Output 'Fullscreen optimizations disabled (legacy exclusive fullscreen)'
} else {
                    $k = 'HKCU:\System\GameConfigStore'
                    foreach ($n in 'GameDVR_FSEBehaviorMode','GameDVR_HonorUserFSEBehaviorMode','GameDVR_DXGIHonorFSEWindowsCompatible','GameDVR_EFSEFeatureFlags') {
                      Remove-ItemProperty -Path $k -Name $n -ErrorAction SilentlyContinue
                    }
                    Write-Output 'Fullscreen optimizations restored (Windows default)'
}
exit 0