# Copies the tablet's GPU firmware where the driver looks for it and installs the driver. Result: gpu-result.txt here.
$ErrorActionPreference = 'Continue'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
Start-Transcript -Path "$here\gpu-result.txt" -Force | Out-Null
$built = [datetime]::SpecifyKind([datetime]'@BUILT@', 'Utc')
if ([datetime]::UtcNow -lt $built) { Set-Date $built.ToLocalTime() | Out-Null }
foreach ($store in 'Root', 'TrustedPublisher') { certutil.exe -f -addstore $store "$here\tb520.cer" | Out-Null; "certificate ${store}: $LASTEXITCODE" }
New-Item -ItemType Directory -Force "$env:SystemRoot\System32\drivers\adreno750" | Out-Null
Copy-Item -Force "$here\fw\*" "$env:SystemRoot\System32\drivers\adreno750"
Write-Host 'The screen can flicker or turn black now. If it stays black for 3 minutes: shut down with the keyboard (Win+X, U, U).'
pnputil.exe /add-driver "$here\drv\Adreno750.inf" /install
"pnputil: $LASTEXITCODE"
Start-Sleep -Seconds 15
Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -match 'QCOM0750|TB710GPU' -or $_.Class -eq 'Display' } | Format-List Status, Problem, FriendlyName, InstanceId
if (Test-Path C:\Users\Public\adreno750.log) { Get-Content C:\Users\Public\adreno750.log -Tail 120 } else { 'no driver log' }
Stop-Transcript | Out-Null
