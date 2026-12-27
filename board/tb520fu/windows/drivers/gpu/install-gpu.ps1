# Copies the tablet's GPU firmware where the driver looks for it and installs the driver. Result: gpu-result.txt here.
$ErrorActionPreference = 'Continue'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
Start-Transcript -Path "$here\gpu-result.txt" -Force | Out-Null
$built = [datetime]::SpecifyKind([datetime]'@BUILT@', 'Utc')
if ([datetime]::UtcNow -lt $built) { Set-Date $built.ToLocalTime() | Out-Null }
foreach ($store in 'Root', 'TrustedPublisher') { certutil.exe -f -addstore $store "$here\tb520.cer" | Out-Null; "certificate ${store}: $LASTEXITCODE" }
New-Item -ItemType Directory -Force "$env:SystemRoot\System32\drivers\adreno750" | Out-Null
Copy-Item -Force "$here\fw\*" "$env:SystemRoot\System32\drivers\adreno750"
Write-Host 'The screen can turn black. If you SEE the screen, press Y within 2 minutes. If you press nothing, the driver is disabled and Windows shuts down.'
pnputil.exe /add-driver "$here\drv\Adreno750.inf" /install
"pnputil: $LASTEXITCODE"
Start-Sleep -Seconds 15
Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -match 'QCOM0750|TB710GPU' -or $_.Class -eq 'Display' } | Format-List Status, Problem, FriendlyName, InstanceId
if (Test-Path C:\Users\Public\adreno750.log) { Get-Content C:\Users\Public\adreno750.log -Tail 120 } else { 'no driver log' }
choice.exe /C YN /T 120 /D N /M 'Do you see the screen correctly? Keep this driver'
if ($LASTEXITCODE -ne 1) {
    'Not confirmed: disabling the GPU device and shutting down.'
    pnputil.exe /disable-device 'ACPI\QCOM0750\0'
    Stop-Transcript | Out-Null
    Stop-Computer -Force
    return
}
'Driver kept.'
Stop-Transcript | Out-Null
