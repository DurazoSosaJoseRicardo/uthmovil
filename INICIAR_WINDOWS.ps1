param(
    [ValidateSet('edge','android')]
    [string]$Plataforma = 'edge',
    [string]$Dispositivo = ''
)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

# Usa la ruta Flutter ya instalada en tu equipo si no está en PATH.
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    $ruta = 'C:\Users\sebas\src\flutter\bin'
    if (Test-Path (Join-Path $ruta 'flutter.bat')) {
        $env:Path = "$ruta;$env:Path"
    } else {
        throw 'No se encontró Flutter. Agrega la carpeta flutter\bin al PATH.'
    }
}

if (-not (Test-Path 'web/index.html') -or -not (Test-Path 'android/app/src/main/AndroidManifest.xml')) {
    flutter create --platforms=android,web --project-name uthmovil .
    if ($LASTEXITCODE -ne 0) { throw 'Falló flutter create.' }
}

$manifest = 'android/app/src/main/AndroidManifest.xml'
if (Test-Path $manifest) {
    $xml = Get-Content $manifest -Raw -Encoding UTF8
    $permissions = @'
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
'@
    if ($xml -notmatch 'android.permission.ACCESS_FINE_LOCATION') {
        $xml = [regex]::Replace($xml, '(<manifest\b[^>]*>)', '$1' + "`r`n" + $permissions, 1)
        Set-Content -Path $manifest -Value $xml -Encoding UTF8
    }
}

flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'Falló flutter pub get.' }

$orionis = 'https://orionis.osoware.com'
Write-Host 'Servidor del profesor:' $orionis
Write-Host 'No necesitas iniciar Django para consultar Orionis.'

if ($Plataforma -eq 'edge') {
    flutter run -d edge --dart-define="API_URL=$orionis"
} elseif (-not [string]::IsNullOrWhiteSpace($Dispositivo)) {
    flutter run -d $Dispositivo --dart-define="API_URL=$orionis"
} else {
    flutter run -d android --dart-define="API_URL=$orionis"
}
if ($LASTEXITCODE -ne 0) { throw 'Falló flutter run. Ejecuta flutter doctor y flutter devices.' }
