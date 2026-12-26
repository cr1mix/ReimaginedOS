# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
param(
    [Parameter(Mandatory = $true)][string]$PostInstall,
    [Parameter(Mandatory = $true)][string]$Extras,
    [Parameter(Mandatory = $true)][string]$Scripts,
    [Parameter(Mandatory = $true)][string]$OutDir
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$PostInstall = [IO.Path]::GetFullPath($PostInstall).TrimEnd('\')
$Extras = [IO.Path]::GetFullPath($Extras).TrimEnd('\')
# scripts the ToolBox shares with the playbook; packed under Extras\
$Scripts = [IO.Path]::GetFullPath($Scripts)
$Shared = @('restore-kernel-protection.ps1', 'ros-cpu.ps1', 'ros-measure.ps1', 'repair-power-plan.ps1')
$OutDir = [IO.Path]::GetFullPath($OutDir)
if (-not (Test-Path -LiteralPath (Join-Path $PostInstall '3-Gaming'))) { throw "Not a ReimaginedOS script pack: $PostInstall" }
foreach ($n in $Shared) { if (-not (Test-Path -LiteralPath (Join-Path $Scripts $n))) { throw "Missing $n in $Scripts" } }
$Diagnostics = [IO.Path]::GetFullPath((Join-Path $Scripts '..\..\Diagnostics\Collect-0.3-Diagnostics.ps1'))
if (-not (Test-Path -LiteralPath $Diagnostics)) { throw "Missing $Diagnostics" }
[IO.Directory]::CreateDirectory($OutDir) | Out-Null

$ExtrasSection = Join-Path $Extras '90-ToolBox-Extras'
$Order = [StringComparer]::OrdinalIgnoreCase
$OIC = [StringComparison]::OrdinalIgnoreCase
$ParamRx = New-Object regex '\[ValidateSet\(([^)]*)\)\]\s*\[string\]\s*\$(\w+)', 'IgnoreCase'
$CatRx = New-Object regex '^(\d+)-(.+)$'
$SuffixRx = New-Object regex '-(Enable|Disable|On|Off|Run)$', 'IgnoreCase'
$WriteRx = New-Object regex 'Write-(?:Output|Host)\s+\(?\s*(?:''([^'']+)''|"([^"]+)")', 'IgnoreCase'
$TopElseRx = New-Object regex '\n\}\s*else\s*\{'
$CloseRx = New-Object regex '\n\}'
$DefaultRx = New-Object regex 'default|restored|re-?enabled|reverted', 'IgnoreCase'
$ConsoleRx = New-Object regex '(?im)^\s*(choice\s|set\s+/p)'
$StatusRx = New-Object regex 'if\s*\(\s*\$\w+\s+-eq\s+''Status''\s*\)', 'IgnoreCase'
$Acronyms = @{
    Cpu = 'CPU'; Gpu = 'GPU'; Nvidia = 'NVIDIA'; Amd = 'AMD'; Nvme = 'NVMe'; Dns = 'DNS'; Smb = 'SMB'; Rtc = 'RTC'; Utc = 'UTC'
    Uefi = 'UEFI'; Ai = 'AI'; Usb = 'USB'; Dep = 'DEP'; Vbs = 'VBS'; Msi = 'MSI'; P2p = 'P2P'
}

function Get-Sorted([string[]]$a) {
    if (-not $a) { return , ([string[]]@()) }
    $c = [string[]]$a.Clone()
    [Array]::Sort($c, $Order)
    return , $c
}

function Get-Pretty([string]$s) {
    $w = $s.Replace('-', ' ').Replace('_', ' ').Split([char[]]@(' '), [StringSplitOptions]::RemoveEmptyEntries)
    return (@($w | ForEach-Object { if ($Acronyms.ContainsKey($_)) { $Acronyms[$_] } else { $_ } }) -join ' ')
}

function Get-Rel([string]$p) {
    if ($p.StartsWith($PostInstall + '\', $OIC)) { return 'PostInstall' + $p.Substring($PostInstall.Length) }
    if ($p.StartsWith($Extras + '\', $OIC)) { return 'Extras' + $p.Substring($Extras.Length) }
    throw "Path outside the pack: $p"
}

function Get-Head([string]$p) {
    $r = New-Object IO.StreamReader $p
    try {
        $lines = New-Object Collections.Generic.List[string]
        for ($i = 0; $i -lt 5; $i++) { $l = $r.ReadLine(); if ($null -eq $l) { break }; $lines.Add($l) }
        return ($lines -join "`n")
    } finally { $r.Dispose() }
}

function Get-StatusHash([string]$p) {
    $t = [IO.File]::ReadAllText($p).Replace("`r`n", "`n")
    $m = $StatusRx.Match($t)
    if ($m.Success) {
        $s = $t.IndexOf('{', $m.Index); $d = 0; $j = $s
        for (; $j -lt $t.Length; $j++) {
            if ($t[$j] -eq '{') { $d++ } elseif ($t[$j] -eq '}') { $d--; if ($d -eq 0) { break } }
        }
        $t = $t.Substring(0, [Math]::Min($t.Length, $j + 1))
    }
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $h = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($t)) } finally { $sha.Dispose() }
    return (-join ($h[0..7] | ForEach-Object { $_.ToString('x2') }))
}

function New-Feature([string]$id, [string]$title, [string]$folder, [string]$kind) {
    return [pscustomobject]@{
        Id = $id; Title = $title; Folder = (Get-Rel $folder); Kind = $kind; Script = $null; Param = 'Mode'
        OnText = ''; OffText = ''; DefaultIsOn = $null; StatusHash = $null; Actions = (New-Object Collections.ArrayList)
    }
}

function New-Action([string]$label, [string]$path, $arg, $param, [bool]$silent, [bool]$console, [bool]$link) {
    return [pscustomobject]@{ Label = $label; Path = $path; Arg = $arg; Param = $param; Silent = $silent; Console = $console; Link = $link }
}

function New-CmdAction([string]$file, [string]$ownerFolder, [bool]$silentAll) {
    $text = ''
    try { $text = [IO.File]::ReadAllText($file) } catch {}
    $label = [IO.Path]::GetFileNameWithoutExtension($file)
    $prefix = [IO.Path]::GetFileName($ownerFolder) + '-'
    if ($label.StartsWith($prefix, $OIC) -and $label.Length -gt $prefix.Length) { $label = $label.Substring($prefix.Length) }
    if ($label.EndsWith('-Run', $OIC)) { $label = $label.Substring(0, $label.Length - 4) }
    if ($label.Length -eq 0 -or $label.Equals('Run', $OIC)) { $label = 'Run' }
    $silent = $silentAll -or ($text.IndexOf('/silent', $OIC) -ge 0)
    return New-Action (Get-Pretty $label) (Get-Rel $file) $null $null $silent $ConsoleRx.IsMatch($text) $false
}

function Read-ToggleTexts($item, [string]$ps1) {
    try {
        $src = [IO.File]::ReadAllText($ps1)
        $on = $src.IndexOf('$Mode -eq ''On''', $OIC)
        if ($on -lt 0) { return }
        $topElse = $TopElseRx.Match($src, $on)
        $onEnd = if ($topElse.Success) { $topElse.Index } else { $src.Length }
        $msgs = $WriteRx.Matches($src.Substring(0, $onEnd), $on)
        if ($msgs.Count -gt 0) { $m = $msgs[$msgs.Count - 1]; $item.OnText = if ($m.Groups[1].Success) { $m.Groups[1].Value } else { $m.Groups[2].Value } }
        if ($topElse.Success) {
            $after = $topElse.Index + $topElse.Length
            $close = $CloseRx.Match($src.Substring($after))
            $offEnd = if ($close.Success) { $after + $close.Index } else { $src.Length }
            $msgs = $WriteRx.Matches($src.Substring(0, $offEnd), $topElse.Index)
            if ($msgs.Count -gt 0) { $m = $msgs[$msgs.Count - 1]; $item.OffText = if ($m.Groups[1].Success) { $m.Groups[1].Value } else { $m.Groups[2].Value } }
        }
        $trim = [char[]]@(':', ' ', '-')
        $item.OnText = $item.OnText.Trim().TrimEnd($trim)
        $item.OffText = $item.OffText.Trim().TrimEnd($trim)
        $onPb = $item.OnText.IndexOf('playbook default', $OIC) -ge 0
        $offPb = $item.OffText.IndexOf('playbook default', $OIC) -ge 0
        $onDef = (-not $onPb) -and $DefaultRx.IsMatch($item.OnText)
        $offDef = (-not $offPb) -and $DefaultRx.IsMatch($item.OffText)
        if ($onPb -ne $offPb) { $item.DefaultIsOn = $offPb }
        elseif ($onDef -ne $offDef) { $item.DefaultIsOn = $onDef }
        else { $item.DefaultIsOn = $null }
    } catch {}
}

function Add-Feature($section, [string]$folder, [bool]$silentAll) {
    $folderName = [IO.Path]::GetFileName($folder)
    $ps1s = [IO.Directory]::GetFiles($folder, '*.ps1')
    $cmds = Get-Sorted @([IO.Directory]::GetFiles($folder) | Where-Object { $_.EndsWith('.cmd', $OIC) -or $_.EndsWith('.bat', $OIC) })

    $modeScript = $null; $paramName = 'Mode'; $modes = [string[]]@()
    foreach ($ps in $ps1s) {
        $m = $ParamRx.Match((Get-Head $ps))
        if (-not $m.Success) { continue }
        $vals = [string[]]@($m.Groups[1].Value.Split(',') | ForEach-Object { $_.Trim().Trim([char[]]@("'", '"')) } | Where-Object { $_.Length -gt 0 })
        if (-not @($vals | Where-Object { $_.Equals('Status', $OIC) }).Count) { continue }
        $modeScript = $ps; $paramName = $m.Groups[2].Value; $modes = $vals; break
    }

    $isToggle = $null -ne $modeScript -and $modes.Count -eq 3 -and [Array]::IndexOf($modes, 'On') -ge 0 -and [Array]::IndexOf($modes, 'Off') -ge 0
    $kind = if ($null -eq $modeScript) { 'Actions' } elseif ($isToggle) { 'Toggle' } else { 'Modes' }
    $item = New-Feature ($section.Key + '/' + $folderName) (Get-Pretty $folderName) $folder $kind
    if ($modeScript) { $item.Script = Get-Rel $modeScript; $item.Param = $paramName; $item.StatusHash = Get-StatusHash $modeScript }
    if ($kind -eq 'Toggle') { Read-ToggleTexts $item $modeScript }

    $realModes = @($modes | Where-Object { -not $_.Equals('Status', $OIC) })
    if ($kind -eq 'Modes' -and -not ($realModes.Count -eq 1 -and $cmds.Count -gt 0)) {
        foreach ($mo in $realModes) { [void]$item.Actions.Add((New-Action $mo (Get-Rel $modeScript) $mo $paramName $false $false $false)) }
    }
    foreach ($c in $cmds) {
        $bn = [IO.Path]::GetFileNameWithoutExtension($c)
        if ($modeScript) {
            $sfx = if ($bn.Contains('-')) { $bn.Substring($bn.LastIndexOf('-') + 1) } else { $bn }
            if ($sfx -eq 'Enable' -or $sfx -eq 'Disable' -or $modes -contains $sfx) { continue }
        }
        [void]$item.Actions.Add((New-CmdAction $c $folder $silentAll))
    }
    if ($kind -eq 'Actions' -and $item.Actions.Count -eq 0) { return }
    [void]$section.Items.Add($item)
}

function Add-LooseFiles($section, [string]$dir) {
    $groups = New-Object Collections.Specialized.OrderedDictionary
    foreach ($f in [IO.Directory]::GetFiles($dir)) {
        if (-not ($f.EndsWith('.cmd', $OIC) -or $f.EndsWith('.bat', $OIC))) { continue }
        $key = $SuffixRx.Replace([IO.Path]::GetFileNameWithoutExtension($f), '')
        if (-not $groups.Contains($key)) { $groups.Add($key, (New-Object Collections.Generic.List[string])) }
        $groups[$key].Add($f)
    }
    foreach ($key in $groups.Keys) {
        $item = New-Feature ($section.Key + '/' + $key) (Get-Pretty $key) $dir 'Actions'
        foreach ($f in (Get-Sorted $groups[$key].ToArray())) { [void]$item.Actions.Add((New-CmdAction $f $dir $false)) }
        [void]$section.Items.Add($item)
    }
}

function New-Section([string]$key, [string]$name) {
    return [pscustomobject]@{ Key = $key; Name = $name; Items = (New-Object Collections.ArrayList) }
}

$sections = New-Object Collections.ArrayList
$cats = foreach ($d in [IO.Directory]::GetDirectories($PostInstall)) {
    $m = $CatRx.Match([IO.Path]::GetFileName($d))
    if ($m.Success) { [pscustomobject]@{ Dir = $d; N = [int]$m.Groups[1].Value; Name = $m.Groups[2].Value.Replace('-', ' ') } }
}
foreach ($c in @($cats | Sort-Object N)) {
    $s = New-Section ([IO.Path]::GetFileName($c.Dir)) $c.Name
    foreach ($sub in (Get-Sorted ([IO.Directory]::GetDirectories($c.Dir)))) { Add-Feature $s $sub $false }
    Add-LooseFiles $s $c.Dir
    if ($s.Items.Count -gt 0) { [void]$sections.Add($s) }
}

$s = New-Section 'Extras' 'ToolBox Extras'
foreach ($sub in (Get-Sorted ([IO.Directory]::GetDirectories($ExtrasSection)))) { Add-Feature $s $sub $true }
if ($s.Items.Count -gt 0) { [void]$sections.Add($s) }

$s = New-Section 'Repair' 'Repair'
foreach ($sub in (Get-Sorted ([IO.Directory]::GetDirectories($PostInstall, 'Repair-*')))) { Add-Feature $s $sub $false }
if ($s.Items.Count -gt 0) { [void]$sections.Add($s) }

$guidesDir = Join-Path $PostInstall 'Guides'
if (Test-Path -LiteralPath $guidesDir) {
    $s = New-Section 'Guides' 'Guides'
    foreach ($sub in [IO.Directory]::GetDirectories($guidesDir)) {
        $name = [IO.Path]::GetFileName($sub)
        $item = New-Feature ('Guides/' + $name) ($name + ' tools') $sub 'Links'
        foreach ($url in [IO.Directory]::GetFiles($sub, '*.url')) {
            $line = @([IO.File]::ReadAllLines($url) | Where-Object { $_.StartsWith('URL=', $OIC) }) | Select-Object -First 1
            if ($null -ne $line) { [void]$item.Actions.Add((New-Action ([IO.Path]::GetFileNameWithoutExtension($url)) $line.Substring(4) $null $null $false $false $true)) }
        }
        if ($item.Actions.Count -gt 0) { [void]$s.Items.Add($item) }
    }
    if ($s.Items.Count -gt 0) { [void]$sections.Add($s) }
}

$files = New-Object Collections.Generic.List[object]
foreach ($f in [IO.Directory]::GetFiles($PostInstall, '*', 'AllDirectories')) {
    $n = [IO.Path]::GetFileName($f)
    if ($n -eq 'desktop.ini' -or $n -eq 'postinstall.ico') { continue }
    $files.Add([pscustomobject]@{ Rel = (Get-Rel $f); Path = $f })
}
foreach ($f in [IO.Directory]::GetFiles($Extras, '*', 'AllDirectories')) { $files.Add([pscustomobject]@{ Rel = (Get-Rel $f); Path = $f }) }
foreach ($n in $Shared) { $files.Add([pscustomobject]@{ Rel = 'Extras\' + $n; Path = (Join-Path $Scripts $n) }) }
$files.Add([pscustomobject]@{ Rel = 'Extras\Collect-0.3-Diagnostics.ps1'; Path = $Diagnostics })
$ordered = @($files | Sort-Object { $_.Rel.ToUpperInvariant() })

$zipPath = Join-Path $OutDir 'pack.zip'
$tmpZip = $zipPath + '.tmp'
if (Test-Path -LiteralPath $tmpZip) { Remove-Item -LiteralPath $tmpZip -Force }
$sha = [Security.Cryptography.SHA256]::Create()
$fs = [IO.File]::Open($tmpZip, 'CreateNew')
try {
    $zip = New-Object IO.Compression.ZipArchive($fs, [IO.Compression.ZipArchiveMode]::Create)
    try {
        $stamp = [DateTimeOffset]::new(2000, 1, 1, 0, 0, 0, [TimeSpan]::Zero)
        foreach ($f in $ordered) {
            $bytes = [IO.File]::ReadAllBytes($f.Path)
            $name = $f.Rel.Replace('\', '/')
            $nb = [Text.Encoding]::UTF8.GetBytes($name.ToUpperInvariant() + "`n")
            [void]$sha.TransformBlock($nb, 0, $nb.Length, $null, 0)
            [void]$sha.TransformBlock($bytes, 0, $bytes.Length, $null, 0)
            $e = $zip.CreateEntry($name, [IO.Compression.CompressionLevel]::Optimal)
            $e.LastWriteTime = $stamp
            $w = $e.Open(); try { $w.Write($bytes, 0, $bytes.Length) } finally { $w.Dispose() }
        }
    } finally { $zip.Dispose() }
} finally { $fs.Dispose() }
[void]$sha.TransformFinalBlock([byte[]]@(), 0, 0)
$packHash = -join ($sha.Hash[0..15] | ForEach-Object { $_.ToString('x2') })
$sha.Dispose()
Move-Item -LiteralPath $tmpZip -Destination $zipPath -Force

function Get-Lit($v) {
    if ($null -eq $v) { return 'null' }
    if ($v -is [bool]) { if ($v) { return 'true' } else { return 'false' } }
    return '@"' + ([string]$v).Replace('"', '""') + '"'
}

$sb = New-Object Text.StringBuilder
[void]$sb.AppendLine('namespace ReimaginedOS.ToolBox.Services;')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('internal static class PackCatalog')
[void]$sb.AppendLine('{')
[void]$sb.AppendLine("    public const string Hash = `"$packHash`";")
[void]$sb.AppendLine("    public const int FileCount = $($ordered.Count);")
[void]$sb.AppendLine('')
[void]$sb.AppendLine('    public static PackSection[] Sections() => new PackSection[]')
[void]$sb.AppendLine('    {')
foreach ($sec in $sections) {
    [void]$sb.AppendLine("        new($(Get-Lit $sec.Key), $(Get-Lit $sec.Name), new PackFeature[]")
    [void]$sb.AppendLine('        {')
    foreach ($it in $sec.Items) {
        $acts = @($it.Actions | ForEach-Object { "new($(Get-Lit $_.Label), $(Get-Lit $_.Path), $(Get-Lit $_.Arg), $(Get-Lit $_.Param), $(Get-Lit $_.Silent), $(Get-Lit $_.Console), $(Get-Lit $_.Link))" }) -join ', '
        [void]$sb.AppendLine("            new($(Get-Lit $it.Id), $(Get-Lit $it.Title), $(Get-Lit $it.Folder), Models.TweakKind.$($it.Kind), $(Get-Lit $it.Script), $(Get-Lit $it.Param), $(Get-Lit $it.OnText), $(Get-Lit $it.OffText), $(Get-Lit $it.DefaultIsOn), $(Get-Lit $it.StatusHash), new PackAction[] { $acts }),")
    }
    [void]$sb.AppendLine('        }),')
}
[void]$sb.AppendLine('    };')
[void]$sb.AppendLine('}')
[IO.File]::WriteAllText((Join-Path $OutDir 'PackCatalog.g.cs'), $sb.ToString(), (New-Object Text.UTF8Encoding $true))

$features = @($sections | ForEach-Object { $_.Items }).Count
$toggles = @($sections | ForEach-Object { $_.Items } | Where-Object { $_.Kind -eq 'Toggle' }).Count
Write-Host "Import-Pack: $($sections.Count) sections, $features features ($toggles toggles), $($ordered.Count) files, pack $packHash"
