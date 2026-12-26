# Creates Serea's own signing key, once. Run from the Serea folder:
#   powershell -ExecutionPolicy Bypass -File android\setup_signing.ps1
#
# Makes serea-release.jks in your user folder and android\key.properties,
# which holds the password for builds. Git ignores both. Never share them.
param(
    [string]$KeyPath = (Join-Path $env:USERPROFILE 'serea-release.jks'),
    [string]$PropsPath = (Join-Path $PSScriptRoot 'key.properties'),
    [SecureString]$Password
)
$ErrorActionPreference = 'Stop'

function ConvertTo-Plain([SecureString]$s) {
    (New-Object System.Net.NetworkCredential('', $s)).Password
}

# A lost key can't be replaced, so never overwrite one.
foreach ($f in $KeyPath, $PropsPath) {
    if (Test-Path $f) {
        Write-Host "Stopped: $f already exists. Nothing was changed." -ForegroundColor Yellow
        exit 1
    }
}

if (-not $Password) {
    Write-Host 'Choose a password for your signing key (what you type stays hidden).'
    $Password = Read-Host 'Password, at least 8 characters' -AsSecureString
    if ((ConvertTo-Plain $Password) -cne (ConvertTo-Plain (Read-Host 'Same password again' -AsSecureString))) {
        Write-Host "The passwords don't match. Nothing was changed. Run it again." -ForegroundColor Yellow
        exit 1
    }
}
$plain = ConvertTo-Plain $Password
if ($plain -notmatch '^[\x21-\x7E]{8,}$') {
    Write-Host 'Use at least 8 English letters, numbers or symbols, without spaces. Nothing was changed.' -ForegroundColor Yellow
    exit 1
}

# Passed through the environment, so it never shows in the list of programs.
$env:SEREA_KEY_PASSWORD = $plain
try {
    & keytool -genkeypair -keystore $KeyPath -storetype PKCS12 -alias serea `
        -keyalg RSA -keysize 4096 -validity 10000 -dname 'CN=Serea' `
        -storepass:env SEREA_KEY_PASSWORD
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $KeyPath)) {
        Write-Host "The key couldn't be created. See the message above." -ForegroundColor Red
        exit 1
    }
} finally {
    Remove-Item Env:SEREA_KEY_PASSWORD
}

# In a .properties file a backslash must be doubled.
$escaped = $plain.Replace('\', '\\')
[IO.File]::WriteAllText($PropsPath, "storeFile=$($KeyPath.Replace('\', '/'))`nstorePassword=$escaped`nkeyAlias=serea`nkeyPassword=$escaped`n")

Write-Host ''
Write-Host 'Done. Your signing key is ready:' -ForegroundColor Green
Write-Host "  $KeyPath"
Write-Host 'Now copy that file to a USB drive and write the password down somewhere safe.'
