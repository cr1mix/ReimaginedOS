param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=[Environment]::GetEnvironmentVariable('DOTNET_CLI_TELEMETRY_OPTOUT','Machine') } catch { $v='' }; 'DET|netfx_env|' + $(if($v -eq '1'){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
    foreach ($n in 'DOTNET_CLI_TELEMETRY_OPTOUT','DOTNET_TRY_CLI_TELEMETRY_OPTOUT','POWERSHELL_TELEMETRY_OPTOUT','VSCMD_SKIP_SENDTELEMETRY','DOCKER_CLI_TELEMETRY_OPTOUT','VS_TELEMETRY_OPT_OUT') { setx $n 1 /M | Out-Null }
    REG DELETE 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment' /V CLOUDSDK_CORE_DISABLE_PROMPTS /F 2>$null | Out-Null
    Write-Output 'Dev CLI telemetry opt-out set (machine: .NET, PowerShell 7, VS developer prompt, Docker)'
} else {
    foreach ($n in 'DOTNET_CLI_TELEMETRY_OPTOUT','DOTNET_TRY_CLI_TELEMETRY_OPTOUT','POWERSHELL_TELEMETRY_OPTOUT','VSCMD_SKIP_SENDTELEMETRY','DOCKER_CLI_TELEMETRY_OPTOUT','VS_TELEMETRY_OPT_OUT','CLOUDSDK_CORE_DISABLE_PROMPTS') { REG DELETE 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment' /V $n /F 2>$null | Out-Null }; Write-Output 'Dev CLI telemetry opt-out removed'
}
exit 0