param([switch]$Silent)
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$ErrorActionPreference = 'SilentlyContinue'
foreach ($p in @((Join-Path $env:SystemDrive 'ReimaginedOS\Scripts\restore-kernel-protection.ps1'), (Join-Path $env:ProgramData 'ReimaginedOS\Scripts\restore-kernel-protection.ps1'))) {
    if (Test-Path -LiteralPath $p) {
        & $p -Force
        if ($LASTEXITCODE -eq 3 -and -not $Silent) {
            $a = Read-Host 'Do you have your BitLocker recovery key? Type YES to continue'
            if ($a -eq 'YES') { & $p -Force -BitLockerOk }
        }
        exit $LASTEXITCODE
    }
}
Write-Host 'restore-kernel-protection.ps1 not found (re-run the playbook or use the ToolBox)'
exit 1
