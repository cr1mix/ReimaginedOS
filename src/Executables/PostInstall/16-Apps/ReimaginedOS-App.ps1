param(
    [Parameter(Mandatory = $true)][ValidateSet('notepad', 'calc', 'viewer', 'taskmgr', 'snip')][string]$App,
    [ValidateSet('On', 'Off')][string]$Mode = 'On',
    [string]$Source = (Join-Path $env:ProgramFiles 'ReimaginedOS ToolBox\Apps\apps.zip')
)
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# Installs or removes one ReimaginedOS app: Program Files\ReimaginedOS\Apps plus a Start menu shortcut. Notepad and Image
# Viewer are also listed under "Open with" and in Settings > Default apps. The Windows apps and your default apps are
# never changed. Removing an app keeps its own settings in %LOCALAPPDATA%\ReimaginedOS.
$ErrorActionPreference = 'Stop'
$info = @{
    notepad = @('Notepad', 'Text editor with tabs', @('.txt', '.log', '.ini', '.md', '.csv', '.cfg'))
    calc    = @('Calculator', 'Standard and scientific calculator', @())
    viewer  = @('Image Viewer', 'Fast picture viewer', @('.jpg', '.jpeg', '.jpe', '.jfif', '.png', '.gif', '.bmp', '.dib', '.webp', '.ico', '.tif', '.tiff'))
    taskmgr = @('Task Manager', 'Processes, performance, startup apps and services', @())
    snip    = @('Snip', 'Screenshot of an area or the whole screen', @())
}[$App]
$name = "ReimaginedOS $($info[0])"
$dir = Join-Path $env:ProgramFiles 'ReimaginedOS\Apps'
$file = "reimaginedos_$App.exe"
$exe = Join-Path $dir $file
$menu = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\ReimaginedOS'
$lnk = Join-Path $menu "$name.lnk"
$cls = 'HKLM:\SOFTWARE\Classes'
$prog = "ReimaginedOS.$App"
$cap = "HKLM:\SOFTWARE\ReimaginedOS\Apps\$App\Capabilities"
$reg = 'HKLM:\SOFTWARE\RegisteredApplications'

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
function Set-Val([string]$key, [string]$n, $v, [string]$t = 'String') {
    if (-not (Test-Path -LiteralPath $key)) { New-Item -Path $key -Force | Out-Null }
    New-ItemProperty -LiteralPath $key -Name $n -Value $v -PropertyType $t -Force | Out-Null
}
function Stop-App {
    $n = 0
    while ($n -lt 20) {
        $run = @(Get-Process -Name "reimaginedos_$App" -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe })
        if (-not $run.Count) { return }
        $run | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 200; $n++
    }
}

try {
    if ($Mode -eq 'On') {
        if (-not (Test-Path -LiteralPath $Source)) { Write-Output "$name could not be installed: $Source is missing. Apply the playbook again."; exit 1 }
        New-Item -ItemType Directory -Force -Path $dir, $menu | Out-Null
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        Stop-App
        $zip = [IO.Compression.ZipFile]::OpenRead($Source)
        try {
            foreach ($f in @($file, 'LICENSE.txt', 'THIRD-PARTY-LICENSES.txt')) {
                $e = $zip.GetEntry($f)
                if (-not $e) { throw "$f is not in $Source" }
                [IO.Compression.ZipFileExtensions]::ExtractToFile($e, (Join-Path $dir $f), $true)
            }
        } finally { $zip.Dispose() }
        $sh = New-Object -ComObject WScript.Shell
        $s = $sh.CreateShortcut($lnk); $s.TargetPath = $exe; $s.WorkingDirectory = '%USERPROFILE%'; $s.Description = $info[1]; $s.Save()
        if ($info[2].Count) {
            $cmd = "`"$exe`" `"%1`""
            Set-Val "$cls\$prog" '(default)' $(if ($App -eq 'viewer') { 'Image' } else { 'Text document' })
            Set-Val "$cls\$prog\DefaultIcon" '(default)' "$exe,0"
            Set-Val "$cls\$prog\Application" 'ApplicationName' $name
            Set-Val "$cls\$prog\shell\open\command" '(default)' $cmd
            Set-Val "$cls\Applications\$file" 'FriendlyAppName' $name
            Set-Val "$cls\Applications\$file\shell\open\command" '(default)' $cmd
            Set-Val $cap 'ApplicationName' $name
            Set-Val $cap 'ApplicationDescription' $info[1]
            foreach ($x in $info[2]) {
                Set-Val "$cap\FileAssociations" $x $prog
                Set-Val "$cls\Applications\$file\SupportedTypes" $x ''
                Set-Val "$cls\$x\OpenWithProgids" $prog ([byte[]]@()) 'None'
            }
            Set-Val $reg $name "Software\ReimaginedOS\Apps\$App\Capabilities"
        }
        Write-Output "$name installed"
    } else {
        Stop-App
        foreach ($p in @($lnk, $exe)) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }
        foreach ($x in $info[2]) { Remove-ItemProperty -LiteralPath "$cls\$x\OpenWithProgids" -Name $prog -Force -ErrorAction SilentlyContinue }
        foreach ($k in @("$cls\$prog", "$cls\Applications\$file", "HKLM:\SOFTWARE\ReimaginedOS\Apps\$App")) { if (Test-Path -LiteralPath $k) { Remove-Item -LiteralPath $k -Recurse -Force } }
        Remove-ItemProperty -LiteralPath $reg -Name $name -Force -ErrorAction SilentlyContinue
        # the last app also takes the license files and the empty folders with it
        if ((Test-Path -LiteralPath $dir) -and -not @(Get-ChildItem -LiteralPath $dir -Filter 'reimaginedos_*.exe').Count) {
            foreach ($f in @('LICENSE.txt', 'THIRD-PARTY-LICENSES.txt')) { Remove-Item -LiteralPath (Join-Path $dir $f) -Force -ErrorAction SilentlyContinue }
            foreach ($d in @($dir, (Split-Path $dir), $menu)) { if ((Test-Path -LiteralPath $d) -and -not @(Get-ChildItem -LiteralPath $d -Force).Count) { Remove-Item -LiteralPath $d -Force } }
        }
        Write-Output "$name removed"
    }
} catch { Write-Output "$name - failed: $($_.Exception.Message)"; exit 1 }
exit 0
