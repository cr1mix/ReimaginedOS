if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$ErrorActionPreference = 'SilentlyContinue'
foreach ($p in @((Join-Path $env:SystemDrive 'ReimaginedOS\Scripts\restore-tuning.ps1'), (Join-Path $env:ProgramData 'ReimaginedOS\Scripts\restore-tuning.ps1'))) {
    if (Test-Path -LiteralPath $p) { & $p; exit 0 }
}
Write-Output 'restore-tuning.ps1 not found - re-run the playbook to stage it'
exit 1
