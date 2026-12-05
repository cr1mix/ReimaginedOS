$ErrorActionPreference = 'SilentlyContinue'
Get-Process -Name Discord -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1
foreach ($d in @('Cache','Code Cache','GPUCache','DawnCache','Crashpad')) {
  Remove-Item -Path (Join-Path $env:APPDATA ("discord\" + $d)) -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Output 'Discord caches cleared'
exit 0