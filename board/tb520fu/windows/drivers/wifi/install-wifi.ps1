# Installs the interrupt bridge first, then the Wi-Fi driver (order of TB710FU-WOA's install_wifi.ps1, MIT). Result: wifi-result.txt here.
$ErrorActionPreference = 'Continue'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
Start-Transcript -Path "$here\wifi-result.txt" -Force | Out-Null
# Windows has no clock driver here and starts in 2024. The certificates need a plausible date.
$built = [datetime]::SpecifyKind([datetime]'@BUILT@', 'Utc')
if ([datetime]::UtcNow -lt $built) { Set-Date $built.ToLocalTime() | Out-Null }
"Windows " + [Environment]::OSVersion.Version + ", " + (Get-Date)
foreach ($store in 'Root', 'TrustedPublisher') { certutil.exe -f -addstore $store "$here\tb520.cer" | Out-Null; "certificate ${store}: $LASTEXITCODE" }

function Install-Package([string]$Folder, [string]$Name) {
    $dir = "$here\$Folder"
    $s = Get-AuthenticodeSignature "$dir\$Name.cat"
    "$Name catalog: $($s.Status) $($s.StatusMessage)"
    if ($s.Status -ne 'Valid') {
        # Second way: a certificate made by this Windows signs a copy. Its private key is deleted afterwards.
        $dir = "$here\local-$Folder"
        New-Item -ItemType Directory -Force $dir | Out-Null
        Copy-Item -Force "$here\$Folder\*" $dir -Exclude '*.cat'
        $cert = New-SelfSignedCertificate -Type CodeSigningCert -Subject "CN=TB520FU Local $Name" -CertStoreLocation Cert:\LocalMachine\My -NotBefore ([datetime]'2024-01-01') -NotAfter ([datetime]'2036-12-31')
        Export-Certificate -Cert $cert -FilePath "$here\$Name.cer" -Force | Out-Null
        foreach ($store in 'Root', 'TrustedPublisher') { certutil.exe -f -addstore $store "$here\$Name.cer" | Out-Null }
        "local sys: " + (Set-AuthenticodeSignature -FilePath "$dir\$Name.sys" -Certificate $cert -HashAlgorithm SHA256).Status
        New-FileCatalog -Path $dir -CatalogFilePath "$dir\$Name.cat" -CatalogVersion 2 | Out-Null
        "local cat: " + (Set-AuthenticodeSignature -FilePath "$dir\$Name.cat" -Certificate $cert -HashAlgorithm SHA256).Status
        Remove-Item -Force ("Cert:\LocalMachine\My\" + $cert.Thumbprint) -DeleteKey
    }
    pnputil.exe /add-driver "$dir\$Name.inf" /install
    "$Name pnputil: $LASTEXITCODE"
}
Install-Package 'tb710wcn' 'tb710wcn'
Start-Sleep -Seconds 2
Install-Package 'qcwlan' 'qcwlanhmt8380'
Start-Sleep -Seconds 10

"=== power and volume keys"
try { & "$here\keys\install_keys.ps1" *>&1 | Out-String } catch { "keys failed: $_" }
# Sleep does not work on this tablet yet: the power key shuts Windows down instead.
powercfg.exe /setacvalueindex SCHEME_CURRENT SUB_BUTTONS PBUTTONACTION 3
powercfg.exe /setdcvalueindex SCHEME_CURRENT SUB_BUTTONS PBUTTONACTION 3
powercfg.exe /setactive SCHEME_CURRENT

"=== bluetooth"
if (Test-Path "$here\bt\install_bt.ps1") {
    # A separate PowerShell: their script ends itself with "exit" on errors.
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$here\bt\install_bt.ps1" *>&1 | Out-String
} else { 'not in this package' }

"=== devices"
Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -match 'TBI0001|VEN_17CB|PNP0A08|TB710001|TB710KEYS' } | Format-List Status, Problem, FriendlyName, InstanceId
"=== network"
Get-NetAdapter -ErrorAction SilentlyContinue | Format-List Name, InterfaceDescription, Status
"=== bridge log"
if (Test-Path C:\Windows\tb710wcn.log) { Get-Content C:\Windows\tb710wcn.log } else { 'no C:\Windows\tb710wcn.log' }
Stop-Transcript | Out-Null
Write-Host ''
Write-Host 'Finished. If there is no Wi-Fi yet: Start - Power - Shut down, wait 30 seconds, start Windows again.' -ForegroundColor Yellow
