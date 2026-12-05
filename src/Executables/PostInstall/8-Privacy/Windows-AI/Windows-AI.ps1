param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$aiM = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'
$aiU = 'HKCU:\Software\Policies\Microsoft\Windows\WindowsAI'
$paint = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint'
$note = 'HKLM:\SOFTWARE\Policies\WindowsNotepad'
$cop = 'HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot'
$paintNames = 'DisableCocreator', 'DisableGenerativeFill', 'DisableImageCreator'
if ($Mode -eq 'Status') {
    try { $v = (Get-ItemProperty -LiteralPath $aiM -Name 'DisableAIDataAnalysis' -ErrorAction Stop).DisableAIDataAnalysis } catch { $v = $null }
    'DET|priv_ai|' + $(if ($v -eq 1) { 'on' } else { 'off' })
    exit 0
}
function Set-Dword([string]$k, [string]$n, [int]$d) {
    if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force | Out-Null }
    Set-ItemProperty -Path $k -Name $n -Value $d -Type DWord -Force
}
if ($Mode -eq 'On') {
    foreach ($k in $aiM, $aiU) { Set-Dword $k 'DisableAIDataAnalysis' 1; Set-Dword $k 'DisableClickToDo' 1 }
    foreach ($n in $paintNames) { Set-Dword $paint $n 1 }
    Set-Dword $note 'DisableAIFeatures' 1
    Set-Dword $cop 'TurnOffWindowsCopilot' 1
    Write-Output 'Windows AI off: Recall snapshots, Click to Do, Paint and Notepad AI, Copilot (sign out to apply)'
} else {
    foreach ($k in $aiM, $aiU) { foreach ($n in 'DisableAIDataAnalysis', 'DisableClickToDo') { Remove-ItemProperty -Path $k -Name $n -ErrorAction SilentlyContinue } }
    foreach ($n in $paintNames) { Remove-ItemProperty -Path $paint -Name $n -ErrorAction SilentlyContinue }
    Remove-ItemProperty -Path $note -Name 'DisableAIFeatures' -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path $cop -Name 'TurnOffWindowsCopilot' -ErrorAction SilentlyContinue
    Write-Output 'Windows AI policies removed (Windows default, sign out to apply)'
}
exit 0
