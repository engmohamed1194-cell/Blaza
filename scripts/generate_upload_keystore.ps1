# Generates a release keystore OUTSIDE the repo (never commit *.jks).
# Prerequisites: JDK keytool on PATH (same as Android Studio's embedded JBR).
#
# Usage:
#   .\scripts\generate_upload_keystore.ps1
#   .\scripts\generate_upload_keystore.ps1 -OutPath "$env:USERPROFILE\secrets\blaza-upload-keystore.jks" -Alias upload

param(
    [string] $OutPath = (Join-Path $env:USERPROFILE "secrets\blaza-upload-keystore.jks"),
    [string] $Alias = "upload"
)

$dir = Split-Path -Parent $OutPath
if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }

if (Test-Path $OutPath) {
    Write-Error "Refusing to overwrite: $OutPath"
    exit 1
}

& keytool -genkeypair -v `
    -storetype JKS `
    -keystore $OutPath `
    -alias $Alias `
    -keyalg RSA `
    -keysize 2048 `
    -validity 10000

Write-Host ""
Write-Host "Keystore created at: $OutPath"
Write-Host "Encode for GitHub Secret RELEASE_KEYSTORE_BASE64 (PowerShell):"
Write-Host "  [Convert]::ToBase64String([IO.File]::ReadAllBytes('$OutPath')) | Set-Clipboard"
Write-Host "Add secrets: RELEASE_STORE_PASSWORD, RELEASE_KEY_ALIAS=$Alias, RELEASE_KEY_PASSWORD"
