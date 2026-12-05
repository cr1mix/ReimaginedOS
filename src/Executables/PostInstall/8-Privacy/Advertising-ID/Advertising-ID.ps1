param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' -ErrorAction Stop).Enabled } catch { $v=1 }; 'DET|priv_ads|' + $(if($v -eq 0){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
                    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' -Name 'Enabled' -Value 0 -Type DWord -Force
                    Write-Output 'Advertising ID disabled'
} else {
                    Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' -Name 'Enabled' -ErrorAction SilentlyContinue
                    Write-Output 'Advertising ID restored (Windows default)'
}
exit 0