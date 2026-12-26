$ErrorActionPreference = 'SilentlyContinue'
$rows = @()
function Get-ProcAcIndex([string]$alias) {
    $q = powercfg /qh SCHEME_CURRENT SUB_PROCESSOR $alias 2>$null | Out-String
    $h = [regex]::Matches($q, '0x([0-9a-fA-F]{8})')
    if ($h.Count -lt 2) { return $null }
    [Convert]::ToInt32($h[$h.Count - 2].Groups[1].Value, 16)
}
function Get-AcDet([string]$alias, [string]$det, [int]$want) { $v = Get-ProcAcIndex $alias; 'DET|' + $det + '|' + $(if ($null -eq $v) {'unknown'} elseif ($v -eq $want) {'on'} else {'off'}) }
function Get-RosWiredNics {
    $skip = 'WAN Miniport|Kernel Debug|Virtual|Loopback|Teredo|ISATAP|6to4|Bluetooth|Wlan|Wi-Fi|Wifi|Wireless|802\.11|Hyper-V|VPN|TAP-'
    foreach ($k in @(Get-ChildItem -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}' -ErrorAction SilentlyContinue)) {
        if ($k.PSChildName -notmatch '^\d{4}$') { continue }
        $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue; $dd = [string]$p.DriverDesc; $cid = [string]$p.ComponentId
        if (-not $dd -or $dd -match $skip -or $cid -match '^(ROOT|SWD)\\' -or $cid -match '^ms_') { continue }
        $k.PSPath
    }
}
$row = try { try { $val=(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\stornvme\Parameters\Device' -ErrorAction Stop).IdlePowerMode } catch { $val=$null }; 'DET|cpu_deep|' + $(if($val -eq 0){'on'}else{'off'}) } catch { 'DET|cpu_deep|unknown' }
$rows += $row
$row = try { try { $pt=Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling' -ErrorAction Stop } catch { $pt=$null }; 'DET|power_throttle|' + $(if($pt.PowerThrottlingOff -eq 1 -or $pt.DefaultPowerThrottlingPolicy -eq 0){'on'}else{'off'}) } catch { 'DET|power_throttle|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -ErrorAction Stop).HwSchMode } catch { $val=1 }; 'DET|gpu_hwsch|' + $(if($val -eq 2){'on'}else{'off'}) } catch { 'DET|gpu_hwsch|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm' -ErrorAction Stop).OverlayTestMode } catch { $val=$null }; 'DET|gpu_mpo|' + $(if($val -eq 5){'on'}else{'off'}) } catch { 'DET|gpu_mpo|unknown' }
$rows += $row
$row = try { $task=Get-ScheduledTask -TaskName 'ReimaginedOS-ShaderClean' -ErrorAction SilentlyContinue; 'DET|gpu_shader_task|' + $(if($null -ne $task){'on'}else{'off'}) } catch { 'DET|gpu_shader_task|unknown' }
$rows += $row
$row = try { $n=0; $all=$true; Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}' -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^\d{4,5}$' } | ForEach-Object { $p=Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue; $d=''+$p.DriverDesc; if ($d -match 'Radeon|AMD All-in-1|AMD FirePro|AMD Instinct' -and $d -notmatch 'BasicDisplay') { $n++; if ($p.DisableDynamicPstate -ne 1 -or $p.PP_Force3DPerformanceMode -ne 1) { $all=$false } } }; 'DET|gpu_amd|' + $(if($n -gt 0 -and $all){'on'}else{'off'}) } catch { 'DET|gpu_amd|unknown' }
$rows += $row
$row = try { try { $p=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR' -Name AllowGameDVR -ErrorAction Stop).AllowGameDVR } catch { $p=$null }; try { $u=(Get-ItemProperty -LiteralPath 'HKCU:\System\GameConfigStore' -Name GameDVR_Enabled -ErrorAction Stop).GameDVR_Enabled } catch { $u=$null }; 'DET|game_dvr|' + $(if($p -eq 0 -or $u -eq 0){'on'}else{'off'}) } catch { 'DET|game_dvr|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games' -ErrorAction Stop).'Scheduling Category' } catch { $val='Medium' }; 'DET|game_tasks|' + $(if($val -eq 'High'){'on'}else{'off'}) } catch { 'DET|game_tasks|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\GameBar' -ErrorAction Stop).AutoGameModeEnabled } catch { $val=1 }; 'DET|game_mode|' + $(if($val -ne 0){'on'}else{'off'}) } catch { 'DET|game_mode|unknown' }
$rows += $row
$row = try { try { $v=[string](Get-ItemProperty -LiteralPath 'HKCU:\Control Panel\Mouse' -Name MouseSpeed -ErrorAction Stop).MouseSpeed } catch { $v='1' }; 'DET|mouse_accel|' + $(if($v.Trim() -ne '0'){'on'}else{'off'}) } catch { 'DET|mouse_accel|unknown' }
$rows += $row
$row = try { $found=$false; foreach ($n in @(Get-RosWiredNics)) { try { if ((Get-ItemProperty -LiteralPath $n -Name PnPCapabilities -ErrorAction Stop).PnPCapabilities -eq 24) { $found=$true } } catch {} }; 'DET|latency_pack|' + $(if($found){'on'}else{'off'}) } catch { 'DET|latency_pack|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\SOFTWARE\Microsoft\input\Settings' -ErrorAction Stop).InsightsEnabled } catch { $val=$null }; 'DET|input_lat|' + $(if($val -eq 0){'on'}else{'off'}) } catch { 'DET|input_lat|unknown' }
$rows += $row
$row = try { try { $m=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization' -Name DODownloadMode -ErrorAction Stop).DODownloadMode } catch { $m=$null }; if ($null -eq $m) { try { $m=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config' -Name DODownloadMode -ErrorAction Stop).DODownloadMode } catch { $m=1 } }; 'DET|delivery_opt|' + $(if($m -in 1,2,3){'on'}else{'off'}) } catch { 'DET|delivery_opt|unknown' }
$rows += $row
$row = try { $pk = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Power'; $he = $pk.HibernateEnabled; if ($null -eq $he) { $he = $pk.HibernateEnabledDefault }; 'DET|hibernate|' + $(if ($null -eq $he) {'unknown'} elseif ($he -eq 1) {'on'} else {'off'}) } catch { 'DET|hibernate|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -ErrorAction Stop).TaskbarAl } catch { $val=1 }; 'DET|v_taskbar|' + $(if($val -eq 1){'on'}else{'off'}) } catch { 'DET|v_taskbar|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -ErrorAction Stop).TaskbarGlomLevel } catch { $val=0 }; 'DET|v_combine|' + $(if($val -eq 0){'on'}else{'off'}) } catch { 'DET|v_combine|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Control Panel\Desktop\WindowMetrics' -ErrorAction Stop).MinAnimate } catch { $val='1' }; 'DET|v_anim|' + $(if($val -eq '1'){'on'}else{'off'}) } catch { 'DET|v_anim|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction Stop).EnableTransparency } catch { $val=1 }; 'DET|v_transp|' + $(if($val -eq 1){'on'}else{'off'}) } catch { 'DET|v_transp|unknown' }
$rows += $row
$row = try { try { $d=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' -Name AllowNewsAndInterests -ErrorAction Stop).AllowNewsAndInterests } catch { $d=$null }; try { $v=(Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name TaskbarDa -ErrorAction Stop).TaskbarDa } catch { $v=1 }; 'DET|v_widgets|' + $(if($d -eq 0 -or $v -eq 0){'off'}else{'on'}) } catch { 'DET|v_widgets|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -ErrorAction Stop).ShowCopilotButton } catch { $val=0 }; 'DET|v_copilot|' + $(if($val -eq 1){'on'}else{'off'}) } catch { 'DET|v_copilot|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -ErrorAction Stop).Hidden } catch { $val=2 }; 'DET|v_hidden|' + $(if($val -eq 1){'on'}else{'off'}) } catch { 'DET|v_hidden|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction Stop).AppsUseLightTheme } catch { $val=1 }; 'DET|dark_mode|' + $(if($val -eq 0){'on'}else{'off'}) } catch { 'DET|dark_mode|unknown' }
$rows += $row
$row = try { try { $exists=Test-Path 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32' } catch { $exists=$false }; 'DET|classic_menu|' + $(if($exists){'on'}else{'off'}) } catch { 'DET|classic_menu|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' -ErrorAction Stop).AllowTelemetry } catch { $val=$null }; 'DET|telemetry_policy|' + $(if($val -eq 0){'on'}else{'off'}) } catch { 'DET|telemetry_policy|unknown' }
$rows += $row
$row = try { try { $txt = Get-Content (Join-Path $env:SystemRoot 'System32\drivers\etc\hosts') -Raw -ErrorAction Stop } catch { $txt = '' }; 'DET|hosts_filter|' + $(if($txt.Contains('0.0.0.0')){'off'}else{'on'}) } catch { 'DET|hosts_filter|unknown' }
$rows += $row
$row = try { try { $v=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' -Name EnableSmartScreen -ErrorAction Stop).EnableSmartScreen } catch { $v=$null }; try { $dbg=[string](Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\smartscreen.exe' -Name Debugger -ErrorAction Stop).Debugger } catch { $dbg='' }; 'DET|smartscreen|' + $(if($v -eq 0 -or $dbg -match 'taskkill'){'off'}else{'on'}) } catch { 'DET|smartscreen|unknown' }
$rows += $row
$row = try { try { $val=[Environment]::GetEnvironmentVariable('DOTNET_CLI_TELEMETRY_OPTOUT','Machine') } catch { $val='' }; 'DET|netfx_env|' + $(if($val -eq '1'){'on'}else{'off'}) } catch { 'DET|netfx_env|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel' -ErrorAction Stop).GlobalTimerResolutionRequests } catch { $val=$null }; 'DET|proc_timers|' + $(if($val -eq 1){'on'}else{'off'}) } catch { 'DET|proc_timers|unknown' }
$rows += $row
$row = try { try { $p=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy' -Name LetAppsRunInBackground -ErrorAction Stop).LetAppsRunInBackground } catch { $p=$null }; try { $g=(Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' -Name GlobalUserDisabled -ErrorAction Stop).GlobalUserDisabled } catch { $g=0 }; 'DET|proc_bgapps|' + $(if($p -eq 2 -or $g -eq 1){'off'}else{'on'}) } catch { 'DET|proc_bgapps|unknown' }
$rows += $row
$row = try { try { $val=(Get-MMAgent).MemoryCompression } catch { $val=$true }; 'DET|proc_memcomp|' + $(if($val){'on'}else{'off'}) } catch { 'DET|proc_memcomp|unknown' }
$rows += $row
$row = try { try { $v=(Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name TdrDelay -ErrorAction Stop).TdrDelay } catch { $v=2 }; 'DET|gpu_tdr|' + $(if($v -ge 8){'on'}else{'off'}) } catch { 'DET|gpu_tdr|unknown' }
$rows += $row
$row = try { try { $g=Get-ItemProperty 'HKCU:\System\GameConfigStore' -ErrorAction Stop; $val=($g.GameDVR_HonorUserFSEBehaviorMode -eq 1 -or $g.GameDVR_DXGIHonorFSEWindowsCompatible -eq 1) } catch { $val=$false }; 'DET|game_fso|' + $(if($val){'on'}else{'off'}) } catch { 'DET|game_fso|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile' -ErrorAction Stop).SystemResponsiveness } catch { $val=20 }; 'DET|game_resp|' + $(if($val -eq 10){'on'}else{'off'}) } catch { 'DET|game_resp|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\NetBT\Parameters' -ErrorAction Stop).EnableLMHOSTS } catch { $val=1 }; 'DET|net_lmhost|' + $(if($val -eq 0){'on'}else{'off'}) } catch { 'DET|net_lmhost|unknown' }
$rows += $row
$row = try { $off=$null; try { $off = -not (Get-SmbServerConfiguration -ErrorAction Stop).EnableSMB1Protocol } catch {}; if ($null -eq $off) { try { $off = ((Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters' -Name SMB1 -ErrorAction Stop).SMB1 -eq 0) } catch { $off=$false } }; 'DET|net_smb1|' + $(if($off){'on'}else{'off'}) } catch { 'DET|net_smb1|unknown' }
$rows += $row
$row = try { $found=$false; foreach ($n in @(Get-RosWiredNics)) { try { if ([string](Get-ItemProperty -LiteralPath $n -Name '*EEE' -ErrorAction Stop).'*EEE' -eq '0') { $found=$true } } catch {} }; 'DET|net_green|' + $(if($found){'on'}else{'off'}) } catch { 'DET|net_green|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -ErrorAction Stop).ShowSecondsInSystemClock } catch { $val=$null }; 'DET|v_clock|' + $(if($val -eq 1){'on'}else{'off'}) } catch { 'DET|v_clock|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings' -ErrorAction Stop).TaskbarEndTask } catch { $val=$null }; 'DET|v_endtask|' + $(if($val -eq 1){'on'}else{'off'}) } catch { 'DET|v_endtask|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -ErrorAction Stop).HideFileExt } catch { $val=1 }; 'DET|v_fileext|' + $(if($val -eq 0){'on'}else{'off'}) } catch { 'DET|v_fileext|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -ErrorAction Stop).EnableSnapAssistFlyout } catch { $val=1 }; 'DET|v_snap|' + $(if($val -ne 0){'on'}else{'off'}) } catch { 'DET|v_snap|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel' -ErrorAction Stop).'{20D04FE0-3AEA-1069-A2D8-08002B30309D}' } catch { $val=1 }; 'DET|v_desktop_pc|' + $(if($val -eq 0){'on'}else{'off'}) } catch { 'DET|v_desktop_pc|unknown' }
$rows += $row
$row = try { try { $v=(Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel' -ErrorAction Stop).'{645FF040-5081-101B-9F08-00AA002F954E}' } catch { $v=$null }; if ($null -eq $v) { $v=0 }; 'DET|v_desktop_bin|' + $(if($v -eq 0){'on'}else{'off'}) } catch { 'DET|v_desktop_bin|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -ErrorAction Stop).TaskbarMn } catch { $val=1 }; 'DET|v_chat|' + $(if($val -ne 0){'on'}else{'off'}) } catch { 'DET|v_chat|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' -ErrorAction Stop).SearchboxTaskbarMode } catch { $val=1 }; 'DET|v_searchbox|' + $(if($val -ne 0){'on'}else{'off'}) } catch { 'DET|v_searchbox|unknown' }
$rows += $row
$row = try { try { $p=Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' -ErrorAction Stop } catch { $p=$null }; 'DET|priv_activity|' + $(if($p -and ($p.EnableActivityFeed -eq 0 -or $p.PublishUserActivities -eq 0)){'on'}else{'off'}) } catch { 'DET|priv_activity|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' -ErrorAction Stop).Enabled } catch { $val=1 }; 'DET|priv_ads|' + $(if($val -eq 0){'on'}else{'off'}) } catch { 'DET|priv_ads|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\InputPersonalization' -ErrorAction Stop).RestrictImplicitInkCollection } catch { $val=$null }; 'DET|priv_input|' + $(if($val -eq 1){'on'}else{'off'}) } catch { 'DET|priv_input|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Siuf\Rules' -ErrorAction Stop).NumberOfSIUFInPeriod } catch { $val=$null }; 'DET|priv_feedback|' + $(if($val -eq 0){'on'}else{'off'}) } catch { 'DET|priv_feedback|unknown' }
$rows += $row
$row = try { try { $v=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' -Name AllowCrossDeviceClipboard -ErrorAction Stop).AllowCrossDeviceClipboard } catch { $v=$null }; 'DET|priv_clip|' + $(if($v -eq 0){'on'}else{'off'}) } catch { 'DET|priv_clip|unknown' }
$rows += $row
$row = try { try { $v=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' -Name DisableAIDataAnalysis -ErrorAction Stop).DisableAIDataAnalysis } catch { $v=$null }; 'DET|priv_ai|' + $(if($v -eq 1){'on'}else{'off'}) } catch { 'DET|priv_ai|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy' -ErrorAction Stop).HasAccepted } catch { $val=$null }; 'DET|priv_voice|' + $(if($val -eq 0){'on'}else{'off'}) } catch { 'DET|priv_voice|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -ErrorAction Stop).HiberbootEnabled } catch { $val=1 }; 'DET|sys_fastboot|' + $(if($val -eq 1){'on'}else{'off'}) } catch { 'DET|sys_fastboot|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\Windows Error Reporting' -ErrorAction Stop).Disabled } catch { $val=$null }; 'DET|sys_wer|' + $(if($val -eq 1){'on'}else{'off'}) } catch { 'DET|sys_wer|unknown' }
$rows += $row
$row = try { try { $state=[string](Get-WindowsReservedStorageState -ErrorAction Stop).ReservedStorageState } catch { $state='' }; 'DET|sys_reserved|' + $(if($state -eq 'Disabled'){'on'}else{'off'}) } catch { 'DET|sys_reserved|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' -ErrorAction Stop).ExcludeWUDriversInQualityUpdate } catch { $val=$null }; 'DET|wu_driver|' + $(if($val -eq 1){'on'}else{'off'}) } catch { 'DET|wu_driver|unknown' }
$rows += $row
$row = try { try { $v=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsStore' -Name AutoDownload -ErrorAction Stop).AutoDownload } catch { $v=$null }; 'DET|wu_store|' + $(if($v -eq 2){'off'}else{'on'}) } catch { 'DET|wu_store|unknown' }
$rows += $row
$row = try { Get-AcDet 'CPMINCORES' 'cpu_park' 100 } catch { 'DET|cpu_park|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -ErrorAction Stop).ShowTaskViewButton } catch { $val=1 }; 'DET|v_taskview|' + $(if($val -eq 1){'on'}else{'off'}) } catch { 'DET|v_taskview|unknown' }
$rows += $row
$row = try { $on=$false; foreach ($k in 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer','HKCU:\Software\Policies\Microsoft\Windows\Explorer') { try { if ((Get-ItemProperty -LiteralPath $k -Name DisableSearchBoxSuggestions -ErrorAction Stop).DisableSearchBoxSuggestions -eq 1) { $on=$true } } catch {} }; 'DET|v_websearch|' + $(if($on){'on'}else{'off'}) } catch { 'DET|v_websearch|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Control Panel\Accessibility\StickyKeys' -ErrorAction Stop).Flags } catch { $val='510' }; 'DET|v_sticky|' + $(if("$val" -eq '506'){'on'}else{'off'}) } catch { 'DET|v_sticky|unknown' }
$rows += $row
$row = try { try { $val=[string](Get-ItemProperty 'HKCU:\Control Panel\Keyboard' -ErrorAction Stop).InitialKeyboardIndicators } catch { $val='0' }; [long]$n=0; $null=[long]::TryParse($val,[ref]$n); 'DET|v_numlock|' + $(if(($n -band 2) -eq 2){'on'}else{'off'}) } catch { 'DET|v_numlock|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -ErrorAction Stop).VerboseStatus } catch { $val=0 }; 'DET|v_verbose|' + $(if($val -eq 1){'on'}else{'off'}) } catch { 'DET|v_verbose|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction Stop).ColorPrevalence } catch { $val=0 }; 'DET|v_darktitle|' + $(if($val -eq 1){'on'}else{'off'}) } catch { 'DET|v_darktitle|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search' -ErrorAction Stop).AllowCortana } catch { $val=1 }; 'DET|priv_cortana|' + $(if($val -eq 0){'on'}else{'off'}) } catch { 'DET|priv_cortana|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' -ErrorAction Stop).TailoredExperiencesWithDiagnosticDataEnabled } catch { $val=1 }; 'DET|priv_tailored|' + $(if($val -eq 0){'on'}else{'off'}) } catch { 'DET|priv_tailored|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\LocationAndSensors' -ErrorAction Stop).DisableLocation } catch { $val=0 }; 'DET|priv_loc|' + $(if($val -eq 1){'on'}else{'off'}) } catch { 'DET|priv_loc|unknown' }
$rows += $row
$row = try { try { $v=[int](Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters' -Name DisabledComponents -ErrorAction Stop).DisabledComponents; $has=$true } catch { $v=0; $has=$false }; 'DET|net_prefv4|' + $(if($has -and (($v -band 0x20) -ne 0)){'on'}else{'off'}) } catch { 'DET|net_prefv4|unknown' }
$rows += $row
$row = try { $t = $null; try { $t = [string](Get-NetTeredoConfiguration -ErrorAction Stop).Type } catch {}; if (-not $t) { $state = netsh interface teredo show state 2>$null | Out-String; if ($state -match 'disabled') { $t = 'Disabled' } }; 'DET|net_teredo|' + $(if ($t -eq 'Disabled') {'on'} else {'off'}) } catch { 'DET|net_teredo|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters' -ErrorAction Stop).EnableICMPRedirect } catch { $val=1 }; 'DET|net_icmpredir|' + $(if($val -eq 0){'on'}else{'off'}) } catch { 'DET|net_icmpredir|unknown' }
$rows += $row
$row = try { try { $val=(Get-Service -Name 'bits' -ErrorAction Stop).StartType } catch { $val='Demand' }; 'DET|svc_bits|' + $(if($val -eq 'Disabled'){'on'}else{'off'}) } catch { 'DET|svc_bits|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' -ErrorAction Stop).NoAutoRebootWithLoggedOnUsers } catch { $val=$null }; 'DET|win_noautorestart|' + $(if($val -eq 1){'on'}else{'off'}) } catch { 'DET|win_noautorestart|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' -ErrorAction Stop).SilentInstalledAppsEnabled } catch { $val=1 }; 'DET|sys_content|' + $(if($val -eq 0){'on'}else{'off'}) } catch { 'DET|sys_content|unknown' }
$rows += $row
$row = try { try { $s=(Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' -Name SystemPaneSuggestionsEnabled -ErrorAction Stop).SystemPaneSuggestionsEnabled } catch { $s=1 }; try { $i=(Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name Start_IrisRecommendations -ErrorAction Stop).Start_IrisRecommendations } catch { $i=1 }; 'DET|sys_suggest|' + $(if($s -eq 0 -or $i -eq 0){'on'}else{'off'}) } catch { 'DET|sys_suggest|unknown' }
$rows += $row
$row = try { $mm='HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'; try { $o=(Get-ItemProperty -LiteralPath $mm -Name FeatureSettingsOverride -ErrorAction Stop).FeatureSettingsOverride } catch { $o=$null }; try { $m=(Get-ItemProperty -LiteralPath $mm -Name FeatureSettingsOverrideMask -ErrorAction Stop).FeatureSettingsOverrideMask } catch { $m=$null }; 'DET|cpu_spectre|' + $(if($null -ne $o -and (($o -band 3) -eq 3) -and $null -ne $m -and (($m -band 3) -eq 3)){'on'}else{'off'}) } catch { 'DET|cpu_spectre|unknown' }
$rows += $row
$row = try { try { $v=(Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management' -Name FeatureSettingsOverride -ErrorAction Stop).FeatureSettingsOverride } catch { $v=0 }; 'DET|downfall_off|' + $(if(([int]$v -band 0x2000000) -ne 0){'on'}else{'off'}) } catch { 'DET|downfall_off|unknown' }
$rows += $row
$row = try { 'DET|startmenu_alt|' + $(if(Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'Open-Shell\StartMenu.exe')){'on'}else{'off'}) } catch { 'DET|startmenu_alt|unknown' }
$rows += $row
$row = try { Get-AcDet 'PERFBOOSTMODE' 'cpu_boost' 2 } catch { 'DET|cpu_boost|unknown' }
$rows += $row
$row = try { Get-AcDet 'IDLEDISABLE' 'cpu_idle' 1 } catch { 'DET|cpu_idle|unknown' }
$rows += $row
$row = try { try { $val=(Get-ItemProperty 'HKLM:\SOFTWARE\NVIDIA Corporation\Global\FTS' -ErrorAction Stop).EnableRID66610_20160715_152522477 } catch { $val=1 }; 'DET|gpu_nvtelemetry|' + $(if($val -eq 0){'on'}else{'off'}) } catch { 'DET|gpu_nvtelemetry|unknown' }
$rows += $row
$row = try { $f = Join-Path $env:ProgramData 'ReimaginedOS\per-game-boost.json'; $n = 0; if (Test-Path -LiteralPath $f) { try { $n = @(Get-Content -LiteralPath $f -Raw | ConvertFrom-Json).Count } catch { $n = 0 } }; 'DET|game_boost|' + $(if($n -gt 0){'on'}else{'off'}) } catch { 'DET|game_boost|unknown' }
$rows += $row
$row = try { $val=(Get-Service -Name 'WlanSvc' -ErrorAction Stop).StartType; 'DET|svc_wifi|' + $(if($val -ne 'Disabled'){'on'}else{'off'}) } catch { 'DET|svc_wifi|unknown' }
$rows += $row
$row = try { $val=(Get-Service -Name 'bthserv' -ErrorAction Stop).StartType; 'DET|svc_bt|' + $(if($val -ne 'Disabled'){'on'}else{'off'}) } catch { 'DET|svc_bt|unknown' }
$rows += $row
$row = try { $val=(Get-Service -Name 'Spooler' -ErrorAction Stop).StartType; 'DET|svc_print|' + $(if($val -ne 'Disabled'){'on'}else{'off'}) } catch { 'DET|svc_print|unknown' }
$rows += $row
$row = try { $val=(Get-Service -Name 'WSearch' -ErrorAction Stop).StartType; 'DET|svc_search|' + $(if($val -ne 'Disabled'){'on'}else{'off'}) } catch { 'DET|svc_search|unknown' }
$rows += $row
$row = try { $val=(Get-Service -Name 'SysMain' -ErrorAction Stop).StartType; 'DET|svc_sysmain|' + $(if($val -ne 'Disabled'){'on'}else{'off'}) } catch { 'DET|svc_sysmain|unknown' }
$rows += $row
$row = try { $val=(Get-Service -Name 'DiagTrack' -ErrorAction Stop).StartType; 'DET|svc_diag|' + $(if($val -ne 'Disabled'){'on'}else{'off'}) } catch { 'DET|svc_diag|unknown' }
$rows += $row
$row = try { $task=Get-ScheduledTask -TaskName 'ReimaginedOS-AppsFolder' -ErrorAction SilentlyContinue; 'DET|startup_apps|' + $(if($task -and $task.State -ne 'Disabled'){'on'}else{'off'}) } catch { 'DET|startup_apps|unknown' }
$rows += $row
$row = try { $val=(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Schedule\Maintenance' -ErrorAction Stop).MaintenanceDisabled; 'DET|disable_maint|' + $(if($val -eq 1){'on'}else{'off'}) } catch { 'DET|disable_maint|off' }
$rows += $row
$row = try { $exePath = Join-Path $env:windir 'System32\Narrator.exe'; 'DET|rm_accessibility|' + $(if(-not (Test-Path -LiteralPath $exePath)){'on'}else{'off'}) } catch { 'DET|rm_accessibility|off' }
$rows += $row
$row = try { $hits = @(Get-ChildItem -LiteralPath (Join-Path $env:SystemRoot 'SystemApps') -Directory -Filter 'MicrosoftWindows.Client.CBS_*' -Force -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.FullName 'SearchHost.exe' } | Where-Object { Test-Path -LiteralPath $_ }).Count; 'DET|searchhost|' + $(if($hits -gt 0){'on'}else{'off'}) } catch { 'DET|searchhost|unknown' }
$rows += $row
$row = try { $val=(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\XblAuthManager' -ErrorAction Stop).Start; 'DET|svc_xbox|' + $(if($val -eq 4){'on'}else{'off'}) } catch { 'DET|svc_xbox|off' }
$rows += $row
$row = try { $val=(Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy' -ErrorAction Stop).LetAppsAccessWebcam; 'DET|priv_camera|' + $(if($val -eq 2){'on'}else{'off'}) } catch { 'DET|priv_camera|off' }
$rows += $row
$row = try { $val=(Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy' -ErrorAction Stop).LetAppsAccessMicrophone; 'DET|priv_mic|' + $(if($val -eq 2){'on'}else{'off'}) } catch { 'DET|priv_mic|off' }
$rows += $row
$row = try { $found=@(Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.ServerAddresses -contains '1.1.1.1' }).Count -gt 0; 'DET|net_dns11|' + $(if($found){'on'}else{'off'}) } catch { 'DET|net_dns11|off' }
$rows += $row
$row = try { $s=[string](Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences' -Name DirectXUserGlobalSettings -ErrorAction SilentlyContinue).DirectXUserGlobalSettings; 'DET|windowed_games|' + $(if($s -match '(^|;)\s*SwapEffectUpgradeEnable=1'){'on'}else{'off'}) } catch { 'DET|windowed_games|unknown' }
$rows += $row
$row = try { $v=(Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name LaunchTo -ErrorAction SilentlyContinue).LaunchTo; 'DET|v_thispc|' + $(if($v -eq 1){'on'}else{'off'}) } catch { 'DET|v_thispc|unknown' }
$rows += $row
$rows | Where-Object { $_ -match '^(DET|SVC)\|' } | ForEach-Object { $parts = $_.Split('|'); '{0,-22} {1}' -f $parts[1], $parts[2] }