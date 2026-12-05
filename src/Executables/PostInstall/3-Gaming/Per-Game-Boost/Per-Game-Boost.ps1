param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$store = Join-Path $env:ProgramData 'ReimaginedOS\per-game-boost.json'

if ($Mode -eq 'Status') {
    $n = 0
    if (Test-Path -LiteralPath $store) { try { $n = @(Get-Content -LiteralPath $store -Raw | ConvertFrom-Json).Count } catch { $n = 0 } }
    'DET|game_boost|' + $(if ($n -gt 0) { 'on' } else { 'off' })
    exit 0
}

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Write-Output 'Administrator rights are required.'; exit 1 }
$gpuKey  = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
$ifeo    = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options'
$records = @()
if (Test-Path -LiteralPath $store) {
    try {
        $pending = New-Object System.Collections.Stack
        $pending.Push((Get-Content -LiteralPath $store -Raw | ConvertFrom-Json))
        while ($pending.Count -gt 0) {
            $o = $pending.Pop()
            if ($o -is [array]) { for ($i = $o.Count - 1; $i -ge 0; $i--) { $pending.Push($o[$i]) } }
            elseif ($null -ne $o -and $o.Kind -and $o.Name) { $records += $o }
        }
    } catch { $records = @() }
}

if ($Mode -eq 'On') {
    $names = @(
        'cs2.exe','VALORANT-Win64-Shipping.exe','FortniteClient-Win64-Shipping.exe','r5apex.exe','r5apex_dx12.exe',
        'RainbowSix.exe','RainbowSix_Vulkan.exe','Overwatch.exe','RocketLeague.exe','cod.exe','cod22-cod.exe','cod23-cod.exe',
        'ModernWarfare.exe','BlackOpsColdWar.exe','GTA5.exe','GTA5_Enhanced.exe','RobloxPlayerBeta.exe','osu!.exe',
        'League of Legends.exe','dota2.exe','TslGame.exe','destiny2.exe','eldenring.exe','Marvel-Win64-Shipping.exe',
        'Discovery.exe','Warframe.x64.exe','DeadByDaylight-Win64-Shipping.exe','DeadByDaylight-EGS-Shipping.exe',
        'GenshinImpact.exe','ZenlessZoneZero.exe','StarRail.exe','Cyberpunk2077.exe','EscapeFromTarkov.exe','HuntGame.exe',
        'DeltaForceClient-Win64-Shipping.exe','RustClient.exe','HaloInfinite.exe','MCC-Win64-Shipping.exe','FPSAimTrainer.exe',
        'AimLab_tb.exe','bf2042.exe','project8.exe','SquadGame.exe','helldivers2.exe','Palworld-Win64-Shipping.exe',
        'SoTGame.exe','valheim.exe','MonsterHunterWilds.exe','witcher3.exe','RDR2.exe','Starfield.exe','BlackDesert64.exe',
        'Wow.exe','Diablo IV.exe','PathOfExile_x64.exe','PathOfExile_x64Steam.exe','PathOfExileSteam.exe','ForzaHorizon5.exe',
        'Stalker2-Win64-Shipping.exe','Chivalry2-Win64-Shipping.exe','HogwartsLegacy.exe','b1-Win64-Shipping.exe',
        'Brawlhalla.exe','FallGuys_client_game.exe','Phasmophobia.exe'
    )
    $want = @{}; foreach ($n in $names) { $want[$n.ToLowerInvariant()] = $true }

    $roots = New-Object System.Collections.Generic.List[string]
    function Add-Root([string]$p) { if ($p -and (Test-Path -LiteralPath $p) -and -not $roots.Contains($p)) { $roots.Add($p) } }
    $steam = $null
    foreach ($k in @('HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'HKLM:\SOFTWARE\Valve\Steam')) {
        $p = Get-ItemProperty $k -ErrorAction SilentlyContinue
        foreach ($v in @($p.SteamPath, $p.InstallPath)) { if ($v -and (Test-Path -LiteralPath $v)) { $steam = $v; break } }
        if ($steam) { break }
    }
    if ($steam) {
        Add-Root (Join-Path $steam 'steamapps\common')
        $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $vdf) {
            foreach ($m in [regex]::Matches((Get-Content -LiteralPath $vdf -Raw), '"path"\s+"([^"]+)"')) { Add-Root ((($m.Groups[1].Value) -replace '\\\\', '\') + '\steamapps\common') }
        }
    }
    $extra = @()
    Get-ChildItem (Join-Path $env:ProgramData 'Epic\EpicGamesLauncher\Data\Manifests') -Filter *.item -ErrorAction SilentlyContinue | ForEach-Object {
        try {
            $j = Get-Content -LiteralPath $_.FullName -Raw | ConvertFrom-Json
            if ($j.InstallLocation) { Add-Root $j.InstallLocation; if ($j.LaunchExecutable) { $extra += (Join-Path $j.InstallLocation $j.LaunchExecutable) } }
        } catch {}
    }
    $pf = @($env:ProgramFiles, ${env:ProgramFiles(x86)})
    foreach ($d in (Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue).DeviceID) {
        foreach ($sub in @('Riot Games', 'Games', 'XboxGames', 'Program Files\Riot Games', 'Program Files\Epic Games', 'SteamLibrary\steamapps\common')) { Add-Root ($d + '\' + $sub) }
    }
    foreach ($b in $pf) {
        foreach ($sub in @('Call of Duty', 'Overwatch', 'World of Warcraft', 'Diablo IV', 'EA Games', 'Electronic Arts', 'Origin Games', 'Ubisoft\Ubisoft Game Launcher\games', 'Rockstar Games', 'Roblox\Versions', 'Epic Games')) { Add-Root (Join-Path $b $sub) }
    }
    Add-Root (Join-Path $env:LOCALAPPDATA 'Roblox\Versions')
    Add-Root (Join-Path $env:LOCALAPPDATA 'osu!')

    Write-Output ('Searching ' + $roots.Count + ' game folders...')
    $found = @{}
    foreach ($r in $roots) {
        Get-ChildItem -LiteralPath $r -Filter *.exe -File -Recurse -Depth 6 -ErrorAction SilentlyContinue | ForEach-Object {
            if ($want.ContainsKey($_.Name.ToLowerInvariant())) { $found[$_.FullName] = $true }
        }
    }
    foreach ($e in $extra) { if ($e -and (Test-Path -LiteralPath $e)) { $found[(Resolve-Path -LiteralPath $e).Path] = $true } }

    $have = @{}; foreach ($x in $records) { $have[$x.Kind + '|' + $x.Name] = $true }
    if (-not (Test-Path $gpuKey)) { New-Item -Path $gpuKey -Force | Out-Null }
    $added = 0
    foreach ($exe in ($found.Keys | Sort-Object)) {
        $leaf = Split-Path $exe -Leaf
        if (-not $have.ContainsKey('gpu|' + $exe) -and $null -eq (Get-ItemProperty -LiteralPath $gpuKey -Name $exe -ErrorAction SilentlyContinue)) {
            New-ItemProperty -LiteralPath $gpuKey -Name $exe -Value 'GpuPreference=2;' -PropertyType String -Force | Out-Null
            $records += [pscustomobject]@{ Kind = 'gpu'; Name = $exe }; $have['gpu|' + $exe] = $true; $added++
        }
        $po = Join-Path $ifeo ($leaf + '\PerfOptions')
        if (-not $have.ContainsKey('prio|' + $leaf) -and $null -eq (Get-ItemProperty -LiteralPath $po -Name CpuPriorityClass -ErrorAction SilentlyContinue)) {
            if (-not (Test-Path -LiteralPath $po)) { New-Item -Path $po -Force | Out-Null }
            New-ItemProperty -LiteralPath $po -Name CpuPriorityClass -Value 3 -PropertyType DWord -Force | Out-Null
            $records += [pscustomobject]@{ Kind = 'prio'; Name = $leaf }; $have['prio|' + $leaf] = $true; $added++
        }
        Write-Output ('  ' + $exe)
    }
    New-Item -ItemType Directory -Force -Path (Split-Path $store) | Out-Null
    if ($records.Count -gt 0) { ConvertTo-Json -InputObject @($records) -Depth 3 | Out-File -LiteralPath $store -Encoding utf8 -Force }
    Write-Output ('Installed games set to the high-performance GPU and High CPU priority (run again after installing new games): ' + $found.Count + ' found, ' + $added + ' values added')
} else {
    $removed = 0
    foreach ($x in $records) {
        if ($x.Kind -eq 'gpu') {
            $cur = (Get-ItemProperty -LiteralPath $gpuKey -Name $x.Name -ErrorAction SilentlyContinue).($x.Name)
            if ($cur -eq 'GpuPreference=2;') { Remove-ItemProperty -LiteralPath $gpuKey -Name $x.Name -Force; $removed++ }
        } elseif ($x.Kind -eq 'prio') {
            $key = Join-Path $ifeo $x.Name; $po = Join-Path $key 'PerfOptions'
            if ((Get-ItemProperty -LiteralPath $po -Name CpuPriorityClass -ErrorAction SilentlyContinue).CpuPriorityClass -eq 3) {
                Remove-ItemProperty -LiteralPath $po -Name CpuPriorityClass -Force; $removed++
                if (-not (Get-Item -LiteralPath $po).Property -and -not (Get-ChildItem -LiteralPath $po)) { Remove-Item -LiteralPath $po -Force }
                if ((Test-Path -LiteralPath $key) -and -not (Get-Item -LiteralPath $key).Property -and -not (Get-ChildItem -LiteralPath $key)) { Remove-Item -LiteralPath $key -Force }
            }
        }
    }
    Remove-Item -LiteralPath $store -Force -ErrorAction SilentlyContinue
    Write-Output ('Per-game GPU and priority settings removed, Windows default restored: ' + $removed + ' values')
}
exit 0
