# Android

Paquete: `com.dcrsoft.turbobros` (definitivo una vez subido a Google Play). Por ahora **requiere mando**
Bluetooth o USB: no hay controles táctiles.

## APK de pruebas (instalar directo en un teléfono)

```powershell
powershell -ExecutionPolicy Bypass -File tools/export_android.ps1
```

Sale en `F:\Dev\TurboBros-v<versión>-android.apk`, firmado con una llave de depuración. No sirve para Play, y no se
puede instalar encima de la versión de Play (ni al revés): hay que desinstalar antes.

## AAB para Google Play

### Una sola vez: la llave de subida

```powershell
& "F:\Dev\Tools\jdk-17\bin\keytool.exe" -genkeypair -v -keystore "F:\Dev\Tools\android-keys\turbobros-upload.jks" -alias turbobros-upload -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=DCRSoft, O=DCRSoft, C=MX"
```

Pide una contraseña. **Respalda el archivo y la contraseña** fuera de esta PC. La llave nunca se sube al repositorio.

### Cada subida

```powershell
powershell -ExecutionPolicy Bypass -File tools/export_android_aab.ps1
```

Pide la contraseña y genera `F:\Dev\TurboBros-v<versión>.aab`. Play exige un número de versión mayor en cada subida:
añade `-VersionCode 2`, `3`, … (y actualiza `version/code` en `export_presets.cfg`).

La primera vez en Play Console, deja activada la **firma de apps de Google Play**: Google guarda la llave final y la
tuya solo sirve para subir.

### Requisitos de compilación en la PC
- Plantilla de Gradle en `android/build` (se extrae de `android_source.zip`, incluido en las plantillas de Godot; la
  carpeta no se sube al repositorio).
- JDK 17 en `F:\Dev\Tools\jdk-17`, SDK de Android con `build-tools;36.1.0`.
- Lo que descarga Gradle queda en `F:\Dev\Tools\gradle-home`.

`tools/export_android_aab.ps1 -Verify` compila con la llave de pruebas para comprobar que todo funciona.
