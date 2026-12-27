# Registers the Adreno Vulkan driver. Needs INSTALL-GPU to have worked. Result: vulkan-result.txt here.
# Undo: delete the registry value named below and C:\Windows\System32\vulkan_freedreno.dll.
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
Start-Transcript -Path "$here\vulkan-result.txt" -Force | Out-Null
Copy-Item -Force "$here\vulkan_freedreno.dll", "$here\freedreno_icd.aarch64.json" "$env:SystemRoot\System32"
$key = 'HKLM:\SOFTWARE\Khronos\Vulkan\Drivers'
New-Item -Path $key -Force | Out-Null
New-ItemProperty -Path $key -Name "$env:SystemRoot\System32\freedreno_icd.aarch64.json" -PropertyType DWord -Value 0 -Force | Out-Null
'Vulkan driver registered.'
Get-PnpDevice -PresentOnly -Class Display | Format-List Status, Problem, FriendlyName
if (Get-Command vulkaninfo.exe -ErrorAction SilentlyContinue) { vulkaninfo.exe --summary } else { 'vulkaninfo not found: install the Vulkan Runtime (ARM64) from vulkan.lunarg.com' }
Stop-Transcript | Out-Null
