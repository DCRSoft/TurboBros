# Compila el AAB para Google Play (compilacion con Gradle), firmado con la llave de subida.
#   powershell -File tools/export_android_aab.ps1                  # pide la contrasena de la llave de subida
#   powershell -File tools/export_android_aab.ps1 -VersionCode 2   # cada subida a Play necesita un numero mayor
#   powershell -File tools/export_android_aab.ps1 -Verify          # solo comprueba que compila (llave de pruebas)
# Requiere: plantilla de Android en android/build, JDK 17 en F:\Dev\Tools y el SDK de Android con build-tools 36.1.0.
# La contrasena no se guarda: solo vive en la memoria de este proceso mientras compila.
param(
	[int]$VersionCode = 0,
	[switch]$Verify,
	[string]$Godot = "F:\Dev\Tools\Godot\Godot_v4.7.2-stable_win64_console.exe",
	[string]$Jdk = "F:\Dev\Tools\jdk-17",
	[string]$Sdk = "$env:LOCALAPPDATA\Android\Sdk",
	[string]$KeyDir = "F:\Dev\Tools\android-keys",
	[string]$Alias = "turbobros-upload"
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
foreach ($p in @("$Jdk\bin\keytool.exe", "$Sdk\build-tools\36.1.0", "$root\android\build\build.gradle")) {
	if (-not (Test-Path $p)) { throw "Falta: $p" }
}
$version = (Get-Content VERSION -Raw).Trim()

if ($Verify) {
	$key = Join-Path $KeyDir "debug.keystore"
	$Alias = "androiddebugkey"
	$pass = "android"
	$out = "$root\build\TurboBros-verificacion.aab"
} else {
	$key = Join-Path $KeyDir "turbobros-upload.jks"
	if (-not (Test-Path $key)) { throw "Falta la llave de subida: $key (creala con keytool; ver docs/ANDROID.md)" }
	$secure = Read-Host "Contrasena de la llave de subida" -AsSecureString
	$pass = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
	$env:TB_KEYPASS = $pass
	& "$Jdk\bin\keytool.exe" -list -keystore $key -alias $Alias -storepass:env TB_KEYPASS | Out-Null
	$ok = $LASTEXITCODE -eq 0
	Remove-Item Env:TB_KEYPASS
	if (-not $ok) { throw "La contrasena o el alias de la llave no son correctos" }
	$out = "F:\Dev\TurboBros-v$version.aab"
}

# Todo lo que descarga Gradle queda en F:\Dev\Tools
$env:GRADLE_USER_HOME = "F:\Dev\Tools\gradle-home"
$env:GRADLE_OPTS = "-Dorg.gradle.daemon=false"   # sin proceso residente: el script termina en cuanto acaba de compilar
$env:JAVA_HOME = $Jdk
$env:ANDROID_HOME = $Sdk
$env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = $key
$env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = $Alias
$env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = $pass
$env:GODOT_ANDROID_KEYSTORE_DEBUG_PATH = Join-Path $KeyDir "debug.keystore"
$env:GODOT_ANDROID_KEYSTORE_DEBUG_USER = "androiddebugkey"
$env:GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD = "android"

# Editor autonomo (sus ajustes no tocan los del editor normal), el mismo que usa export_android.ps1
$tool = "F:\Dev\Tools\GodotAndroid"
$exe = Join-Path $tool (Split-Path $Godot -Leaf)
if (-not (Test-Path $exe)) { throw "Falta el editor autonomo: ejecuta antes tools/export_android.ps1" }
$settings = Get-ChildItem "$tool\editor_data" -Filter "editor_settings-4*.tres" | Select-Object -First 1
$lines = Get-Content $settings.FullName | Where-Object { $_ -notmatch "^export/android/(android_sdk_path|java_sdk_path)" }
$lines += "export/android/android_sdk_path = `"$($Sdk.Replace('\','/'))`""
$lines += "export/android/java_sdk_path = `"$($Jdk.Replace('\','/'))`""
[IO.File]::WriteAllLines($settings.FullName, $lines, (New-Object Text.UTF8Encoding $false))

# Preset temporal: Gradle y formato AAB (el del repositorio sigue generando el APK de pruebas)
$backup = Get-Content export_presets.cfg -Raw
try {
	$parts = $backup -split "\[preset\.1\.options\]", 2
	$options = $parts[1] -replace 'gradle_build/use_gradle_build=false', "gradle_build/use_gradle_build=true`ngradle_build/export_format=1"
	if ($VersionCode -gt 0) { $options = $options -replace 'version/code=\d+', "version/code=$VersionCode" }
	[IO.File]::WriteAllText((Join-Path $root "export_presets.cfg"), $parts[0] + "[preset.1.options]" + $options, (New-Object Text.UTF8Encoding $false))
	New-Item -ItemType Directory -Force build | Out-Null
	if (Test-Path $out) { Remove-Item $out }
	& $exe --headless --path . --import | Out-Null
	& $exe --headless --path . --export-release "Android" $out
	if (-not (Test-Path $out)) { throw "El export no genero el AAB (codigo $LASTEXITCODE)" }
}
finally {
	[IO.File]::WriteAllText((Join-Path $root "export_presets.cfg"), $backup)
	$env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = ""
	$pass = $null
}
$f = Get-Item $out
Write-Host ("AAB: {0} ({1:N1} MB)" -f $f.FullName, ($f.Length / 1MB))
Write-Host ("SHA-256: " + (Get-FileHash $out -Algorithm SHA256).Hash.ToLower())
if ($Verify) { Write-Host "Firmado con la llave de PRUEBAS: este archivo NO se sube a Play." }
