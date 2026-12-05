$ErrorActionPreference = 'SilentlyContinue'
Get-Process -Name steam -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1
$steam = @($env:ProgramFiles, ${env:ProgramFiles(x86)} | ForEach-Object { Join-Path $_ 'Steam' } | Where-Object { Test-Path $_ } | Select-Object -First 1)
if ($steam) {
  Remove-Item -Path (Join-Path $steam 'appcache\httpcache') -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item -Path (Join-Path $steam 'config\htmlcache') -Recurse -Force -ErrorAction SilentlyContinue
  Write-Output 'Steam caches cleared (games untouched)'
} else { Write-Output 'Steam not found' }
exit 0