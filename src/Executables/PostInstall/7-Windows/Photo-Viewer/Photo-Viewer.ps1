param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# Classic Windows Photo Viewer: its files still ship with Windows, only the registration for these types was dropped.
# Windows protects the default-app choice, so the app is picked once in Settings or with Open with > Always.
$ErrorActionPreference = 'SilentlyContinue'
$cap = 'HKLM:\SOFTWARE\Microsoft\Windows Photo Viewer\Capabilities\FileAssociations'
$cls = 'HKLM:\SOFTWARE\Classes'
$types = [ordered]@{ '.jpg' = 'Jpeg'; '.jpeg' = 'Jpeg'; '.jpe' = 'Jpeg'; '.jfif' = 'Jpeg'; '.png' = 'Png'; '.bmp' = 'Bitmap'; '.dib' = 'Bitmap'; '.gif' = 'Gif'; '.ico' = 'Icon' }
$names = [ordered]@{ Jpeg = 'JPEG Image'; Png = 'PNG Image'; Bitmap = 'Bitmap Image'; Gif = 'GIF Image'; Icon = 'Icon' }
if ($Mode -eq 'Status') {
    $v = (Get-ItemProperty $cap -ErrorAction SilentlyContinue).'.png'
    'DET|photoviewer|' + $(if ($v -eq 'PhotoViewer.FileAssoc.Png') { 'on' } else { 'off' })
    exit 0
}
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
if (-not (Test-Path "$env:ProgramFiles\Windows Photo Viewer\PhotoViewer.dll")) { Write-Output 'PhotoViewer.dll is missing on this PC - nothing was changed.'; exit 1 }
function Set-Val([string]$key, [string]$name, $value, [string]$type = 'String') {
    if (-not (Test-Path $key)) { New-Item $key -Force | Out-Null }
    New-ItemProperty $key -Name $name -Value $value -PropertyType $type -Force | Out-Null
}
if ($Mode -eq 'On') {
    foreach ($k in $names.Keys) {
        $c = "$cls\PhotoViewer.FileAssoc.$k"
        Set-Val $c '(default)' $names[$k]
        Set-Val $c 'ImageOptionFlags' 1 'DWord'
        Set-Val $c 'FriendlyTypeName' '@%ProgramFiles%\Windows Photo Viewer\PhotoViewer.dll,-3043' 'ExpandString'
        Set-Val "$c\DefaultIcon" '(default)' '%SystemRoot%\System32\imageres.dll,-72' 'ExpandString'
        Set-Val "$c\shell\open" 'MuiVerb' '@%ProgramFiles%\Windows Photo Viewer\photoviewer.dll,-3043' 'ExpandString'
        Set-Val "$c\shell\open\command" '(default)' '%SystemRoot%\System32\rundll32.exe "%ProgramFiles%\Windows Photo Viewer\PhotoViewer.dll", ImageView_Fullscreen %1' 'ExpandString'
        Set-Val "$c\shell\open\DropTarget" 'Clsid' '{FFE2A43C-56B9-4bf5-9A79-CC6D4285608A}'
    }
    foreach ($e in $types.Keys) {
        Set-Val $cap $e "PhotoViewer.FileAssoc.$($types[$e])"
        Set-Val "$cls\$e\OpenWithProgids" "PhotoViewer.FileAssoc.$($types[$e])" ([byte[]]@()) 'None'
    }
    Start-Process 'ms-settings:defaultapps?registeredAppMachine=Windows%20Photo%20Viewer'
    Write-Output 'Windows Photo Viewer registered for JPEG, PNG, BMP, GIF and ICO - choose it once in the Settings page that opened, or with Open with > Always'
} else {
    foreach ($e in $types.Keys) {
        Remove-ItemProperty "$cls\$e\OpenWithProgids" -Name "PhotoViewer.FileAssoc.$($types[$e])" -ErrorAction SilentlyContinue
        Remove-ItemProperty $cap -Name $e -ErrorAction SilentlyContinue
    }
    foreach ($k in $names.Keys) { Remove-Item "$cls\PhotoViewer.FileAssoc.$k" -Recurse -Force -ErrorAction SilentlyContinue }
    Write-Output 'Photo Viewer back to the Windows default (TIFF only); images open in Photos'
}
exit 0
