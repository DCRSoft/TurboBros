# Prueba de red real: lanza DOS procesos de Godot (anfitrión y cliente) en localhost y comprueba una carrera completa.
#   powershell -File tools/net_test.ps1 [-Mode 0|1|2] [-Relay]   (0 carrera libre, 1 copa, 2 eliminación)
# Con -Relay arranca además el servidor de salas y los dos equipos juegan a través de él.
# Con -Server <dirección> juegan a través de un servidor de salas ya instalado (puerto 24680).
param([int]$Mode = 0, [switch]$Relay, [string]$Server = "")
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$godot = "F:\Dev\Tools\Godot\Godot_v4.7.2-stable_win64_console.exe"
$port = Get-Random -Minimum 24700 -Maximum 24990
$addr = "127.0.0.1"
if ($Server) { $addr = $Server; $port = 24680 }
$work = Join-Path $root ".tmp_net_test"
if (Test-Path $work) { Remove-Item $work -Recurse -Force }
New-Item -ItemType Directory $work | Out-Null
$scene = "res://scenes/debug/net_selftest.tscn"

function Start-Role($role, $extra) {
	$log = Join-Path $work "$role.log"
	$err = Join-Path $work "$role.err"
	$args = @("--headless", "--path", $root, $scene, "--", "--role=$role", "--port=$port", "--mode=$Mode") + $extra
	if ($Relay -or $Server) { $args += "--relay" }
	Start-Process -FilePath $godot -ArgumentList $args -RedirectStandardOutput $log -RedirectStandardError $err -PassThru -WindowStyle Hidden
}

$relayProc = $null
if ($Relay -and -not $Server) {   # se copia la carpeta del servidor para comprobar que funciona sola
	$srv = Join-Path $work "server"
	Copy-Item (Join-Path $root "server") $srv -Recurse
	$relayProc = Start-Process -FilePath $godot -ArgumentList @("--headless", "--script", (Join-Path $srv "relay_server.gd"), "--", "--port=$port", "--bind=127.0.0.1") `
		-RedirectStandardOutput (Join-Path $work "relay.log") -RedirectStandardError (Join-Path $work "relay.err") -WorkingDirectory $srv -PassThru -WindowStyle Hidden
	Start-Sleep -Seconds 3
}
$hostProc = Start-Role "host" @("--addr=$addr")
Start-Sleep -Seconds 5
$clientProc = Start-Role "client" @("--addr=$addr")
$deadline = (Get-Date).AddSeconds(450)
while ((-not $hostProc.HasExited -or -not $clientProc.HasExited) -and (Get-Date) -lt $deadline) { Start-Sleep -Seconds 2 }
foreach ($p in @($hostProc, $clientProc)) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force; Write-Host "TIMEOUT: se cerró un proceso" } }

$fail = 0
if ($relayProc) {
	if ($relayProc.HasExited) { Write-Host "FAIL  el servidor de salas se cerró"; $fail++ }
	else { Stop-Process -Id $relayProc.Id -Force; Start-Sleep -Seconds 1 }
	$bad = Get-Content (Join-Path $work "relay.log"), (Join-Path $work "relay.err") | Where-Object { $_ -match "ERROR" }
	if ($bad) { $bad | Select-Object -First 5 | ForEach-Object { Write-Host "relay: $_" }; $fail++ }
	Get-Content (Join-Path $work "relay.log") | Select-Object -First 6 | ForEach-Object { Write-Host "relay: $_" }
}
foreach ($role in "host", "client") {
	$lines = Get-Content (Join-Path $work "$role.log") | Where-Object { $_ -match "^\[$role\]" -or $_ -match "SCRIPT ERROR" }
	$lines | ForEach-Object { Write-Host $_ }
	if (-not ($lines | Where-Object { $_ -match "NETTEST OK" })) { $fail++ }
	$errs = Get-Content (Join-Path $work "$role.log") | Where-Object { $_ -match "SCRIPT ERROR|Parse Error" }
	if ($errs) { $fail++ }
}
$hostRes = (Get-Content (Join-Path $work "host.log") | Where-Object { $_ -match "RESULT " } | Select-Object -First 1)
$cliRes = (Get-Content (Join-Path $work "client.log") | Where-Object { $_ -match "RESULT " } | Select-Object -First 1)
$a = ($hostRes -replace "^\[host\] ", "")
$b = ($cliRes -replace "^\[client\] ", "")
if ($a -and $a -eq $b) { Write-Host "PASS  los dos equipos ven los mismos resultados: $a" } else { Write-Host "FAIL  resultados distintos: host='$a' cliente='$b'"; $fail++ }

Remove-Item $work -Recurse -Force
if ($fail -eq 0) { Write-Host "RESULTADO: TODO OK" } else { Write-Host "RESULTADO: $fail FALLOS" }
exit $fail
