param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# Same tasks as the wizard option "Disable extra scheduled tasks" (scheduled-tasks-extra.yml). Off remembers which tasks
# were on, and On turns exactly those back on (all of them when nothing was saved).
$ErrorActionPreference = 'SilentlyContinue'
$tasks = @(
    '\Microsoft\Windows\.NET Framework\.NET Framework NGEN v4.0.30319',
    '\Microsoft\Windows\.NET Framework\.NET Framework NGEN v4.0.30319 64',
    '\Microsoft\Windows\.NET Framework\.NET Framework NGEN v4.0.30319 64 Critical',
    '\Microsoft\Windows\.NET Framework\.NET Framework NGEN v4.0.30319 Critical',
    '\Microsoft\Windows\AccountHealth\RecoverabilityToastTask',
    '\Microsoft\Windows\Application Experience\MareBackup',
    '\Microsoft\Windows\CertificateServicesClient\AikCertEnrollTask',
    '\Microsoft\Windows\CertificateServicesClient\KeyPreGenTask',
    '\Microsoft\Windows\Clip\License Validation',
    '\Microsoft\Windows\Data Integrity Scan\Data Integrity Check And Scan',
    '\Microsoft\Windows\Defrag\ScheduledDefrag',
    '\Microsoft\Windows\Diagnosis\UnexpectedCodepath',
    '\Microsoft\Windows\DiskCleanup\SilentCleanup',
    '\Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticResolver',
    '\Microsoft\Windows\DiskFootprint\StorageSense',
    '\Microsoft\Windows\ExploitGuard\ExploitGuard MDM policy Refresh',
    '\Microsoft\Windows\Hotpatch\Monitoring',
    '\Microsoft\Windows\International\Synchronize Language Settings',
    '\Microsoft\Windows\MUI\LPRemove',
    '\Microsoft\Windows\MemoryDiagnostic\AutomaticOfflineMemoryDiagnostic',
    '\Microsoft\Windows\Mobile Broadband Accounts\MNO Metadata Parser',
    '\Microsoft\Windows\NetCfg\BindingWorkItemQueueHandler',
    '\Microsoft\Windows\PI\Sqm-Tasks',
    '\Microsoft\Windows\PerformanceTrace\RequestTrace',
    '\Microsoft\Windows\PerformanceTrace\WhesvcToast',
    '\Microsoft\Windows\Power Efficiency Diagnostics\AnalyzeSystem',
    '\Microsoft\Windows\Printing\EduPrintProv',
    '\Microsoft\Windows\Printing\PrintJobCleanupTask',
    '\Microsoft\Windows\Printing\PrinterCleanupTask',
    '\Microsoft\Windows\Ras\MobilityManager',
    '\Microsoft\Windows\Security\Pwdless\IntelligentPwdlessTask',
    '\Microsoft\Windows\SettingSync\BackgroundUploadTask',
    '\Microsoft\Windows\Shell\IndexerAutomaticMaintenance',
    '\Microsoft\Windows\SideShow\AutoWake',
    '\Microsoft\Windows\SideShow\GadgetManager',
    '\Microsoft\Windows\SideShow\SessionAgent',
    '\Microsoft\Windows\SideShow\SystemDataProviders',
    '\Microsoft\Windows\SoftwareProtectionPlatform\SvcRestartTaskLogon',
    '\Microsoft\Windows\SoftwareProtectionPlatform\SvcRestartTaskNetwork',
    '\Microsoft\Windows\SpacePort\SpaceAgentTask',
    '\Microsoft\Windows\Storage Tiers Management\Storage Tiers Management Initialization',
    '\Microsoft\Windows\Sustainability\PowerGridForecastTask',
    '\Microsoft\Windows\SysMain\ResPriStaticDbSync',
    '\Microsoft\Windows\SysMain\WsSwapAssessmentTask',
    '\Microsoft\Windows\Task Manager\Interactive',
    '\Microsoft\Windows\UpdateOrchestrator\AC Power Download',
    '\Microsoft\Windows\UpdateOrchestrator\AC Power Install',
    '\Microsoft\Windows\UpdateOrchestrator\Backup Scan',
    '\Microsoft\Windows\UpdateOrchestrator\Battery Saver Deferred Install',
    '\Microsoft\Windows\UpdateOrchestrator\Driver Install',
    '\Microsoft\Windows\UpdateOrchestrator\Maintenance Install',
    '\Microsoft\Windows\UpdateOrchestrator\MusUx_LogonUpdateResults',
    '\Microsoft\Windows\UpdateOrchestrator\MusUx_UpdateInterval',
    '\Microsoft\Windows\UpdateOrchestrator\OobeExpedite',
    '\Microsoft\Windows\UpdateOrchestrator\Policy Install',
    '\Microsoft\Windows\UpdateOrchestrator\Reboot',
    '\Microsoft\Windows\UpdateOrchestrator\Reboot_AC',
    '\Microsoft\Windows\UpdateOrchestrator\Reboot_Battery',
    '\Microsoft\Windows\UpdateOrchestrator\Refresh Settings',
    '\Microsoft\Windows\UpdateOrchestrator\Report policies',
    '\Microsoft\Windows\UpdateOrchestrator\Resume On Boot',
    '\Microsoft\Windows\UpdateOrchestrator\Schedule Maintenance Work',
    '\Microsoft\Windows\UpdateOrchestrator\Schedule Retry Scan',
    '\Microsoft\Windows\UpdateOrchestrator\Schedule Scan',
    '\Microsoft\Windows\UpdateOrchestrator\Schedule Scan Static Task',
    '\Microsoft\Windows\UpdateOrchestrator\Schedule Wake To Work',
    '\Microsoft\Windows\UpdateOrchestrator\Schedule Work',
    '\Microsoft\Windows\UpdateOrchestrator\Start Oobe Expedite Work',
    '\Microsoft\Windows\UpdateOrchestrator\StartOobeAppsScan',
    '\Microsoft\Windows\UpdateOrchestrator\StartOobeAppsScanAfterUpdate',
    '\Microsoft\Windows\UpdateOrchestrator\StartOobeAppsScan_LicenseAccepted',
    '\Microsoft\Windows\UpdateOrchestrator\StartOobeAppsScan_OobeAppReady',
    '\Microsoft\Windows\UpdateOrchestrator\UIEOrchestrator',
    '\Microsoft\Windows\UpdateOrchestrator\USO_Broker_Display',
    '\Microsoft\Windows\UpdateOrchestrator\USO_UxBroker',
    '\Microsoft\Windows\UpdateOrchestrator\USO_UxBroker_Display',
    '\Microsoft\Windows\UpdateOrchestrator\USO_UxBroker_ReadyToReboot',
    '\Microsoft\Windows\UpdateOrchestrator\UUS Failover Task',
    '\Microsoft\Windows\UpdateOrchestrator\Universal Orchestrator Idle Start',
    '\Microsoft\Windows\UpdateOrchestrator\Universal Orchestrator Start',
    '\Microsoft\Windows\UpdateOrchestrator\UpdateAssistant',
    '\Microsoft\Windows\UpdateOrchestrator\UpdateAssistantAllUsersRun',
    '\Microsoft\Windows\UpdateOrchestrator\UpdateAssistantCalendarRun',
    '\Microsoft\Windows\UpdateOrchestrator\UpdateAssistantWakeupRun',
    '\Microsoft\Windows\UpdateOrchestrator\UpdateModelTask',
    '\Microsoft\Windows\UpdateOrchestrator\WakeToWork',
    '\Microsoft\Windows\User Profile Service\HiveUploadTask',
    '\Microsoft\Windows\WaaSMedic\PerformRemediation',
    '\Microsoft\Windows\WinINet\CacheTask',
    '\Microsoft\Windows\Windows Defender\Windows Defender Cache Maintenance',
    '\Microsoft\Windows\Windows Defender\Windows Defender Cleanup',
    '\Microsoft\Windows\Windows Defender\Windows Defender Scheduled Scan',
    '\Microsoft\Windows\Windows Defender\Windows Defender Verification',
    '\Microsoft\Windows\Windows Filtering Platform\BfeOnServiceStartTypeChange',
    '\Microsoft\Windows\WindowsAI\ClickToDo\ModelCachingIdle',
    '\Microsoft\Windows\WindowsAI\ClickToDo\ModelCachingLimit',
    '\Microsoft\Windows\WindowsAI\ClickToDo\ModelCachingUpdate',
    '\Microsoft\Windows\WindowsBackup\AutomaticBackup',
    '\Microsoft\Windows\WindowsBackup\ConfigNotification',
    '\Microsoft\Windows\WindowsUpdate\AUScheduledInstall',
    '\Microsoft\Windows\WindowsUpdate\AUSessionConnect',
    '\Microsoft\Windows\WindowsUpdate\Automatic App Update',
    '\Microsoft\Windows\WindowsUpdate\RUXIM\PLUGScheduler',
    '\Microsoft\Windows\WindowsUpdate\Scheduled Start',
    '\Microsoft\Windows\WindowsUpdate\Scheduled Start With Network',
    '\Microsoft\Windows\WindowsUpdate\sih',
    '\Microsoft\Windows\WindowsUpdate\sihboot',
    '\Microsoft\Windows\WindowsUpdate\sihpostreboot'
)
# the scheduler's own interface: Get-ScheduledTask needs about 20 seconds for this list
$sch = New-Object -ComObject Schedule.Service; $sch.Connect(); $root = $sch.GetFolder('\')
function Get-Task([string]$t) { try { $root.GetTask($t) } catch {} }
if ($Mode -eq 'Status') {
    $found = @($tasks | ForEach-Object { Get-Task $_ } | Where-Object { $_ })
    $off = @($found | Where-Object { -not $_.Enabled }).Count
    'DET|v_xtasks|' + $(if ($found.Count -gt 0 -and $off -ge ($found.Count / 2)) { 'off' } else { 'on' })
    exit 0
}
$bk = 'C:\ReimaginedOS-ServiceBackup\extra-tasks-on.txt'
$saved = @(Get-Content -LiteralPath $bk | Where-Object { $_ })
$n = 0; $was = @()
foreach ($t in $tasks) {
    $st = Get-Task $t; if (-not $st) { continue }
    if ($Mode -eq 'On') {
        if ($saved.Count -and $saved -notcontains $t) { continue }
        $st.Enabled = $true
    } else {
        if (-not $st.Enabled) { continue }
        $was += $t
    }
    $n++
}
if ($Mode -eq 'On') {
    Remove-Item -LiteralPath $bk -Force
    Write-Output "Extra scheduled tasks restored to Windows default ($n tasks enabled)"
} else {
    if ($was.Count) {
        New-Item -ItemType Directory -Force -Path (Split-Path $bk) | Out-Null
        Set-Content -LiteralPath $bk -Value @(($saved + $was) | Select-Object -Unique) -Encoding ascii -Force
        if (-not (Test-Path -LiteralPath $bk)) { Write-Output 'The backup could not be written - nothing was changed.'; exit 1 }
        foreach ($t in $was) { (Get-Task $t).Enabled = $false }
    }
    Write-Output "Extra background scheduled tasks disabled ($n tasks)"
}
exit 0
