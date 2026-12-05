param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    $t=Get-ScheduledTask -TaskName 'ReimaginedOS-ShaderClean' -ErrorAction SilentlyContinue; 'DET|gpu_shader_task|' + $(if($null -ne $t){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
                    $dir = Join-Path $env:SystemRoot 'ReimaginedOS'
                    New-Item -ItemType Directory -Force -Path $dir | Out-Null
                    $dst = Join-Path $dir 'shader-cache-clean.ps1'
                    if (-not (Test-Path $dst)) {
                      $src = Join-Path $env:ProgramData 'ReimaginedOS\shader-cache-clean.ps1'
                      if (Test-Path $src) { Copy-Item $src $dst -Force }
                      else {
                        $shaderLines = @(
                    '$ErrorActionPreference = ''SilentlyContinue'''
                    'Get-ChildItem ''C:\Users'' -Directory -ErrorAction SilentlyContinue | ForEach-Object {'
                    '    $local = Join-Path $_.FullName ''AppData\Local'''
                    '    $targets = @('
                    '        (Join-Path $local ''NVIDIA\DXCache''),'
                    '        (Join-Path $local ''NVIDIA\GLCache''),'
                    '        (Join-Path $local ''AMD\DxCache''),'
                    '        (Join-Path $local ''AMD\DxcCache''),'
                    '        (Join-Path $local ''D3DSCache'')'
                    '    )'
                    '    foreach ($t in $targets) {'
                    '        if (Test-Path -LiteralPath $t) {'
                    '            Get-ChildItem -LiteralPath $t -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue'
                    '        }'
                    '    }'
                    '}'
                    )
                    $shaderLines -join [Environment]::NewLine | Set-Content -Path $dst -Encoding UTF8
                      }
                    }
                    $runFile = Join-Path $dir 'shader-cache-clean.ps1'
                    schtasks /create /tn "ReimaginedOS-ShaderClean" /tr ("`"" + (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') + "`" -NoProfile -ExecutionPolicy Bypass -File `"" + $runFile + "`"") /sc weekly /d SUN /st 03:00 /ru SYSTEM /rl HIGHEST /f | Out-Null
                    Write-Output 'Weekly shader cache cleanup scheduled (Sunday 03:00)'
} else {
                    schtasks /delete /tn "ReimaginedOS-ShaderClean" /f | Out-Null
                    Write-Output 'Weekly shader cache cleanup removed (script kept at %SystemRoot%\ReimaginedOS for manual runs)'
}
exit 0