if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
& bcdedit /set nx OptIn 2>$null | Out-Null
$vcs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction SilentlyContinue
if ([string]$vcs.Model -match 'Virtual Machine|VirtualBox|VMware|KVM|QEMU|Bochs|Parallels|Virtual Platform|bhyve') {
    Write-Host 'VM detected - DEP/NX boot setting skipped (hypervisor manages NX in VMs)'
    exit 0
}
Write-Host 'DEP OptIn set - reboot required'