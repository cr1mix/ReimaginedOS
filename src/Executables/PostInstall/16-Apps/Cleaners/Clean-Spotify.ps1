$ErrorActionPreference = 'SilentlyContinue'
Get-Process -Name Spotify -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1
Remove-Item -Path (Join-Path $env:LOCALAPPDATA 'Spotify\Browser') -Recurse -Force -ErrorAction SilentlyContinue
Get-ChildItem -Path (Join-Path $env:APPDATA 'Spotify') -Filter '*cache*' -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
Write-Output 'Spotify caches cleared (downloads kept)'
exit 0