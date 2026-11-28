# Compila el APK de pruebas (firmado con una llave de depuracion) en esta PC, sin instalar nada fuera de F:\Dev.
#   powershell -File tools/export_android.ps1
# Requiere: plantillas de Android de Godot 4.7.2 y JDK 17 en F:\Dev\Tools, y el SDK de Android.
param(
	[string]$Godot = "F:\Dev\Tools\Godot\Godot_v4.7.2-stable_win64_console.exe",
	[string]$Templates = "F:\Dev\Tools\GodotTemplates\4.7.2",
	[string]$Jdk = "F:\Dev\Tools\jdk-17",
	[string]$Sdk = "$env:LOCALAPPDATA\Android\Sdk",
	[string]$KeyDir = "F:\Dev\Tools\android-keys",
	[string]$Out = "F:\Dev\TurboBros-v0.1.0-android.apk"
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
foreach ($p in @("$Templates\android_debug.apk", "$Jdk\bin\keytool.exe", "$Sdk\platform-tools\adb.exe")) {
	if (-not (Test-Path $p)) { throw "Falta: $p" }
}

# Copia del editor en modo autonomo (_sc_): sus ajustes viven junto a el y no tocan los del editor normal
$tool = "F:\Dev\Tools\GodotAndroid"
New-Item -ItemType Directory -Force $tool | Out-Null
$exe = Join-Path $tool "Godot_android_console.exe"
$main = $Godot.Replace("_console.exe", ".exe")
if (-not (Test-Path $exe)) {
	Copy-Item $main (Join-Path $tool (Split-Path $main -Leaf))
	Copy-Item $Godot (Join-Path $tool (Split-Path $Godot -Leaf))
}
$exe = Join-Path $tool (Split-Path $Godot -Leaf)
if (-not (Test-Path "$tool\_sc_")) { New-Item -ItemType File "$tool\_sc_" | Out-Null }

# Llave de depuracion (solo para pruebas; fuera del repositorio)
$key = Join-Path $KeyDir "debug.keystore"
if (-not (Test-Path $key)) {
	New-Item -ItemType Directory -Force $KeyDir | Out-Null
	& "$Jdk\bin\keytool.exe" -genkeypair -keystore $key -storepass android -keypass android -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" | Out-Null
}
$env:GODOT_ANDROID_KEYSTORE_DEBUG_PATH = $key
$env:GODOT_ANDROID_KEYSTORE_DEBUG_USER = "androiddebugkey"
$env:GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD = "android"
$env:JAVA_HOME = $Jdk
$env:ANDROID_HOME = $Sdk

# Rutas del SDK y del JDK en los ajustes del editor autonomo
$settings = Get-ChildItem "$tool\editor_data" -Filter "editor_settings-4*.tres" -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $settings) {
	& $exe --headless --editor --quit --path $root | Out-Null
	$settings = Get-ChildItem "$tool\editor_data" -Filter "editor_settings-4*.tres" | Select-Object -First 1
}
if (-not $settings) { throw "El editor no creo sus ajustes" }
$lines = Get-Content $settings.FullName | Where-Object { $_ -notmatch "^export/android/(android_sdk_path|java_sdk_path)" }
$lines += "export/android/android_sdk_path = `"$($Sdk.Replace('\','/'))`""
$lines += "export/android/java_sdk_path = `"$($Jdk.Replace('\','/'))`""
[IO.File]::WriteAllLines($settings.FullName, $lines, (New-Object Text.UTF8Encoding $false))

# Preset temporal con las plantillas locales
$backup = Get-Content export_presets.cfg -Raw
try {
	$dbg = "$Templates\android_debug.apk".Replace("\", "/")
	$rel = "$Templates\android_release.apk".Replace("\", "/")
	$parts = $backup -split "\[preset\.1\.options\]", 2
	$options = $parts[1] -replace 'custom_template/debug=""', "custom_template/debug=`"$dbg`"" -replace 'custom_template/release=""', "custom_template/release=`"$rel`""
	[IO.File]::WriteAllText((Join-Path $root "export_presets.cfg"), $parts[0] + "[preset.1.options]" + $options, (New-Object Text.UTF8Encoding $false))
	New-Item -ItemType Directory -Force build | Out-Null
	if (Test-Path build\TurboBros.apk) { Remove-Item build\TurboBros.apk }
	& $exe --headless --path . --import | Out-Null
	& $exe --headless --path . --export-debug "Android" "build/TurboBros.apk"
	if (-not (Test-Path build\TurboBros.apk)) { throw "El export no genero el APK (codigo $LASTEXITCODE)" }
}
finally {
	[IO.File]::WriteAllText((Join-Path $root "export_presets.cfg"), $backup)
}
Copy-Item build\TurboBros.apk $Out -Force
$f = Get-Item $Out
Write-Host ("APK: {0} ({1:N1} MB)" -f $f.FullName, ($f.Length / 1MB))
Write-Host ("SHA-256: " + (Get-FileHash $Out -Algorithm SHA256).Hash.ToLower())
