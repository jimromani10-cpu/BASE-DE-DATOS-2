# =====================================================================
# EventoPe | Cassandra 4.1 | Replicacion/Scripts/1. Verificar_Replicacion.ps1
# Replicacion ASINCRONICA multi-datacenter (dc_lima <-> dc_regiones).
# Se ejecuta en el HOST (PowerShell) porque detiene/arranca el nodo cass2.
#   powershell -ExecutionPolicy Bypass -File ".\1. Verificar_Replicacion.ps1"
# Requiere: Scripts 1, 2 y 5 ejecutados (usa el superusuario dba_eventope,
# porque el login de 'cassandra' exige QUORUM y falla con un DC caido).
# =====================================================================
$ErrorActionPreference = 'Continue'
function Invoke-Cql([string]$Nodo, [string]$Cql) {
  docker exec $Nodo cqlsh localhost -u dba_eventope -p DbaCass_2026 --request-timeout=60 -e $Cql 2>&1 | ForEach-Object { "$_" } |
    Where-Object { $_ -and $_ -notmatch 'password on the command line|credentials file|pytz|^System\.Management\.Automation\.RemoteException$' }
}
function Get-Filas([string]$Nodo) {
  $o = Invoke-Cql $Nodo 'CONSISTENCY LOCAL_ONE; SELECT COUNT(*) FROM eventope_ks.lecturas_qr_por_evento WHERE id_evento = 8888 AND fecha = ''2026-12-15'';'
  ($o | Where-Object { $_ -match '^\s*\d+\s*$' } | Select-Object -First 1).Trim()
}
Get-Date

Write-Output "`n=== 1) Topologia: 2 datacenters, 1 nodo cada uno ==="
docker exec cass1 nodetool status
docker exec cass1 nodetool describecluster
Invoke-Cql cass1 'SELECT keyspace_name, replication FROM system_schema.keyspaces WHERE keyspace_name IN (''eventope_ks'', ''system_auth'');'

Write-Output "`n=== 2) Ubicacion de una particion (evento 1, dia 2026-12-15) ==="
Write-Output "Cada DC guarda 1 replica => la particion vive en ambos nodos:"
docker exec cass1 nodetool getendpoints eventope_ks lecturas_qr_por_evento '1:2026-12-15'

Write-Output "`n=== 3) Escritura en dc_lima (LOCAL_ONE) y lectura inmediata en dc_regiones ==="
Invoke-Cql cass1 'DELETE FROM eventope_ks.lecturas_qr_por_evento WHERE id_evento = 8888 AND fecha = ''2026-12-15'';' | Out-Null
$sw = [Diagnostics.Stopwatch]::StartNew()
Invoke-Cql cass1 'CONSISTENCY LOCAL_ONE; INSERT INTO eventope_ks.lecturas_qr_por_evento (id_evento, fecha, fecha_hora, id_lectura, id_entrada, id_puerta, id_dispositivo, resultado, latencia_ms) VALUES (8888, ''2026-12-15'', toTimestamp(now()), now(), ''REPL-1'', ''P-1'', ''TAB-001'', ''VALIDO'', 100);'
$n = Get-Filas cass2
$sw.Stop()
Write-Output ("Filas visibles en cass2 (dc_regiones): {0}   tiempo escritura+lectura: {1} ms" -f $n, $sw.ElapsedMilliseconds)

Write-Output "`n=== 4) Falla del datacenter dc_regiones (se detiene cass2) ==="
docker stop cass2 | Out-Null
Start-Sleep -Seconds 15
docker exec cass1 nodetool status
Write-Output "-- 4.1 Escritura LOCAL_ONE en dc_lima: DEBE FUNCIONAR (alta disponibilidad)"
1..5 | ForEach-Object {
  Invoke-Cql cass1 ("CONSISTENCY LOCAL_ONE; INSERT INTO eventope_ks.lecturas_qr_por_evento (id_evento, fecha, fecha_hora, id_lectura, id_entrada, id_puerta, id_dispositivo, resultado, latencia_ms) VALUES (8888, '2026-12-15', toTimestamp(now()), now(), 'HINT-{0}', 'P-2', 'TAB-002', 'VALIDO', 120);" -f $_)
}
Write-Output ("Filas en cass1 con cass2 caido: {0}" -f (Get-Filas cass1))
Write-Output "-- 4.2 Escritura EACH_QUORUM (exige ambos DC): DEBE FALLAR (Unavailable)"
Invoke-Cql cass1 'CONSISTENCY EACH_QUORUM; INSERT INTO eventope_ks.lecturas_qr_por_evento (id_evento, fecha, fecha_hora, id_lectura, id_entrada, id_puerta, id_dispositivo, resultado, latencia_ms) VALUES (8888, ''2026-12-15'', toTimestamp(now()), now(), ''NO-DEBE'', ''P-3'', ''TAB-003'', ''VALIDO'', 1);'
Write-Output "-- 4.3 Hints guardados en cass1 para entregarlos a cass2 (hinted handoff)"
docker exec cass1 nodetool statushandoff
docker exec cass1 sh -c "nodetool flush; ls -l /var/lib/cassandra/hints/"

Write-Output "`n=== 5) Recuperacion: se reinicia cass2 y recibe los hints ==="
docker start cass2 | Out-Null
$ok = $false
for ($i = 0; $i -lt 30 -and -not $ok; $i++) {
  Start-Sleep -Seconds 10
  $st = docker exec cass1 nodetool status 2>$null
  if (($st | Select-String '^UN').Count -ge 2) { $ok = $true }
}
docker exec cass1 nodetool status
Start-Sleep -Seconds 20   # tiempo para la entrega de hints
Write-Output ("Filas en cass2 tras la reconexion: {0}  (esperado 6 = 1 + 5 escritas con el nodo caido)" -f (Get-Filas cass2))
Write-Output "-- Reparacion anti-entropia (garantiza consistencia aunque un hint se pierda)"
docker exec cass1 nodetool repair -full eventope_ks lecturas_qr_por_evento | Select-Object -Last 3
Write-Output ("Filas en cass2 tras repair: {0}" -f (Get-Filas cass2))

Write-Output "`n=== 6) Limpieza de las filas de prueba ==="
Invoke-Cql cass1 'CONSISTENCY ALL; DELETE FROM eventope_ks.lecturas_qr_por_evento WHERE id_evento = 8888 AND fecha = ''2026-12-15'';'
Get-Date
Write-Output "=== FIN: replicacion asincronica multi-DC verificada ==="
