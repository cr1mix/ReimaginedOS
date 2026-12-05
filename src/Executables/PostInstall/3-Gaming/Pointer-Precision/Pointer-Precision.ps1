param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$key = 'HKCU:\Control Panel\Mouse'
if ($Mode -eq 'Status') {
    try { $v = [string](Get-ItemProperty -LiteralPath $key -Name 'MouseSpeed' -ErrorAction Stop).MouseSpeed } catch { $v = '1' }
    'DET|mouse_accel|' + $(if ($v.Trim() -ne '0') { 'on' } else { 'off' })
    exit 0
}
function Set-MouseParams([int]$t1, [int]$t2, [int]$speed) {
    foreach ($kv in @(@('MouseSpeed', $speed), @('MouseThreshold1', $t1), @('MouseThreshold2', $t2))) {
        Remove-ItemProperty -LiteralPath $key -Name $kv[0] -Force -ErrorAction SilentlyContinue
        New-ItemProperty -LiteralPath $key -Name $kv[0] -Value ([string]$kv[1]) -PropertyType String -Force -ErrorAction SilentlyContinue | Out-Null
    }
    try {
        Add-Type -Namespace ROS -Name Spi -MemberDefinition '[DllImport("user32.dll", SetLastError = true)] public static extern bool SystemParametersInfo(uint a, uint b, int[] c, uint d);' -ErrorAction Stop
        return [ROS.Spi]::SystemParametersInfo(0x0004, 0, [int[]]@($t1, $t2, $speed), 0x3)
    } catch { return $false }
}
if ($Mode -eq 'On') {
    $live = Set-MouseParams 6 10 1
    Write-Output ('Pointer precision on (Windows default)' + $(if ($live) { ', applied now' } else { ', sign out to apply' }))
} else {
    $live = Set-MouseParams 0 0 0
    Write-Output ('Pointer precision off, 1:1 pointer movement' + $(if ($live) { ' (applied now)' } else { ' (sign out to apply)' }))
}
exit 0
