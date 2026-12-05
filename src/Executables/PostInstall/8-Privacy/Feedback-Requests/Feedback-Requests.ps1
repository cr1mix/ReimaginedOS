param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKCU:\Software\Microsoft\Siuf\Rules' -ErrorAction Stop).NumberOfSIUFInPeriod } catch { $v=$null }; 'DET|priv_feedback|' + $(if($v -eq 0){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
                    if (-not (Test-Path -LiteralPath 'HKCU:\Software\Microsoft\Siuf\Rules')) { New-Item -Path 'HKCU:\Software\Microsoft\Siuf\Rules' -Force -ErrorAction SilentlyContinue | Out-Null }
                    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Siuf\Rules' -Name 'NumberOfSIUFInPeriod' -Value 0 -Type DWord -Force
                    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Siuf\Rules' -Name 'PeriodInNanoSeconds' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
                    Write-Output 'Windows feedback requests disabled'
} else {
                    Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Siuf\Rules' -Name 'NumberOfSIUFInPeriod' -ErrorAction SilentlyContinue
                    Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Siuf\Rules' -Name 'PeriodInNanoSeconds' -ErrorAction SilentlyContinue
                    Write-Output 'Windows feedback restored (Windows default)'
}
exit 0