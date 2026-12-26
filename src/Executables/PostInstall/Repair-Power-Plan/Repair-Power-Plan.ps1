# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
foreach ($p in @((Join-Path $PSScriptRoot '..\..\Extras\repair-power-plan.ps1'), (Join-Path $env:ProgramData 'ReimaginedOS\Scripts\repair-power-plan.ps1'), (Join-Path $env:SystemDrive 'ReimaginedOS\Scripts\repair-power-plan.ps1'))) {
    if (Test-Path -LiteralPath $p) { & $p -Force; exit $LASTEXITCODE }
}
Write-Output 'repair-power-plan.ps1 not found - re-run the playbook or use the ToolBox'
exit 1
