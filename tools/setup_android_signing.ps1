<#
.SYNOPSIS
Creates or inspects a persistent Android release keystore for SJB Venue Hub & Staff Console,
wires gitignored key.properties files for local APK builds, and prints the SHA-1/SHA-256
fingerprints plus GitHub Actions secret values needed for Google Sign-In on Android APKs.
#>
param(
    [string]$KeyAlias = "sjb_upload",
    [string]$DName = "CN=SJB Institute of Technology, OU=Venue Hub, O=SJBIT, L=Bengaluru, S=Karnataka, C=IN",
    [switch]$ForceRegenerate
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$renterAndroid = Join-Path $repoRoot "apps\venue_booking_app\android"
$staffAndroid = Join-Path $repoRoot "apps\staff_console\android"
$renterKeystore = Join-Path $renterAndroid "app\upload-keystore.jks"
$staffKeystore = Join-Path $staffAndroid "app\upload-keystore.jks"

if (-not (Get-Command keytool -ErrorAction SilentlyContinue)) {
    throw "JDK 'keytool' not found on PATH. Install JDK 17+ or add its bin directory to PATH."
}

$password = $env:ANDROID_KEYSTORE_PASSWORD
if ([string]::IsNullOrWhiteSpace($password)) {
    # Generate a random 24-char alphanumeric password if none was supplied.
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $bytes = New-Object byte[] 24
    $rng.GetBytes($bytes)
    $chars = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789"
    $password = -join ($bytes | ForEach-Object { $chars[$_ % $chars.Length] })
}

if ($ForceRegenerate -and (Test-Path $renterKeystore)) {
    Remove-Item $renterKeystore -Force
}

if (-not (Test-Path $renterKeystore)) {
    Write-Host "Generating persistent release keystore at $renterKeystore ..."
    & keytool -genkeypair `
        -v `
        -keystore $renterKeystore `
        -keyalg RSA `
        -keysize 2048 `
        -validity 10000 `
        -alias $KeyAlias `
        -storepass $password `
        -keypass $password `
        -dname $DName | Out-Null
} else {
    Write-Host "Using existing keystore at $renterKeystore"
}

Copy-Item $renterKeystore $staffKeystore -Force

$propsContent = @"
storeFile=upload-keystore.jks
storePassword=$password
keyAlias=$KeyAlias
keyPassword=$password
"@

Set-Content -Path (Join-Path $renterAndroid "key.properties") -Value $propsContent -Encoding Ascii
Set-Content -Path (Join-Path $staffAndroid "key.properties") -Value $propsContent -Encoding Ascii

Write-Host ""
Write-Host "=== Register this Android OAuth 2.0 Client ID in Google Cloud Console ==="
Write-Host "Package name: edu.sjbit.venuehub.venue_booking_app"
& keytool -list -v -keystore $renterKeystore -alias $KeyAlias -storepass $password |
    Select-String -Pattern "SHA1:|SHA256:"

$b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($renterKeystore))
Write-Host ""
Write-Host "=== Optional GitHub Actions Secrets (so CI APKs keep the exact same SHA-1) ==="
Write-Host "ANDROID_KEY_ALIAS=$KeyAlias"
Write-Host "ANDROID_KEYSTORE_PASSWORD=$password"
Write-Host "ANDROID_KEY_PASSWORD=$password"
Write-Host "ANDROID_KEYSTORE_BASE64=<printed below>"
Write-Output $b64
