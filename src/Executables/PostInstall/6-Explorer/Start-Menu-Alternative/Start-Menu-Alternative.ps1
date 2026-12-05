param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$menuExe = Join-Path ${env:ProgramFiles} 'Open-Shell\StartMenu.exe'
function Get-OpenShellProduct {
    foreach ($root in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall')) {
        foreach ($k in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
            $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue
            if ([string]$p.DisplayName -like 'Open-Shell*' -and $k.PSChildName -match '^\{[0-9A-Fa-f-]{36}\}$') { return $k.PSChildName }
        }
    }
    return $null
}
if ($Mode -eq 'Status') {
    'DET|startmenu_alt|' + $(if (Test-Path -LiteralPath $menuExe) { 'on' } else { 'off' })
    exit 0
}
if ($Mode -eq 'On') {
    if (Test-Path -LiteralPath $menuExe) { Write-Output 'Open-Shell is already installed'; exit 0 }
    $url = 'https://github.com/Open-Shell/Open-Shell-Menu/releases/download/v4.4.196/OpenShellSetup_4_4_196.exe'
    $dst = Join-Path $env:TEMP 'OpenShellSetup_4_4_196.exe'
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $url -OutFile $dst -UseBasicParsing -TimeoutSec 300 -ErrorAction Stop
        if ((Get-Item -LiteralPath $dst -ErrorAction Stop).Length -lt 8000000) { Remove-Item -LiteralPath $dst -Force; Write-Output 'ERR: download incomplete - nothing installed'; exit 1 }
        Start-Process -FilePath $dst -ArgumentList '/qn', '/norestart' -Wait
        Remove-Item -LiteralPath $dst -Force -ErrorAction SilentlyContinue
    } catch { Write-Output 'ERR: Open-Shell download/install failed (check internet)'; exit 1 }
    if (Test-Path -LiteralPath $menuExe) {
        if (-not (Test-Path -LiteralPath 'HKLM:\SOFTWARE\OpenShell\OpenShell')) { New-Item -Path 'HKLM:\SOFTWARE\OpenShell\OpenShell' -Force | Out-Null }
        Set-ItemProperty -Path 'HKLM:\SOFTWARE\OpenShell\OpenShell' -Name 'Update' -Value 0 -Type DWord -Force
    }
    Write-Output 'Open-Shell classic Start menu installed (press Win to open it)'
} else {
    $code = Get-OpenShellProduct
    if ($code) { Start-Process -FilePath 'msiexec.exe' -ArgumentList '/x', $code, '/qn', '/norestart' -Wait }
    if (Test-Path -LiteralPath $menuExe) { Write-Output 'ERR: Open-Shell uninstall did not finish - use Settings > Apps'; exit 1 }
    Write-Output 'Open-Shell removed, Windows Start menu restored (Windows default)'
}
exit 0
