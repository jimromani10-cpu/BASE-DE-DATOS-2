# =====================================================================
# EventoPe | Ejecutar_2_Oracle.ps1
# Levanta Oracle 21c XE y ejecuta TODOS los scripts en orden. Evidencias en
# "5. Evidencias\2_Oracle" (incluye SET AUTOTRACE ON / SET TIMING ON) y
# respaldos (logs RMAN + Data Pump) en "4. Backups\oracle".
# La primera vez la imagen tarda varios minutos en crear la base.
# Uso: powershell -ExecutionPolicy Bypass -File .\Ejecutar_2_Oracle.ps1
# =====================================================================
. (Join-Path $PSScriptRoot '_comun.ps1')
Initialize-Evidencia '2_Oracle'
$dir = Join-Path $PSScriptRoot '3.2 Oracle'

Write-Titulo 'docker compose up -d'
docker compose -f (Join-Path $dir 'docker\docker-compose.yml') up -d
Wait-Hasta 'Oracle XE listo (DATABASE IS READY TO USE)' {
  [bool](docker logs oracle-xe 2>&1 | Select-String -SimpleMatch 'DATABASE IS READY TO USE' -Quiet)
} 1800 | Out-Null

Initialize-Contenedor oracle-xe
docker exec -u root oracle-xe sh -c 'mkdir -p /opt/oracle/backup/rman /opt/oracle/backup/datapump /opt/oracle/backup/logs && chown -R oracle /opt/oracle/backup'
$mapa = [ordered]@{
  '01.sql' = '1. Base_datos.sql';        '02.sql' = '2. Tablas.sql'
  '03.sql' = '3. Indices.sql';           '04.sql' = '4. Procedure_Functions.sql'
  '05.sql' = '5. Usuario.sql';           '06.sql' = '6. Data.sql'
  '07.sql' = '7. Backups_Restore.sql';   '08.sql' = '8. Pruebas.sql'
}
foreach ($k in $mapa.Keys) { Copy-Script oracle-xe (Join-Path $dir $mapa[$k]) $k }
Copy-Script oracle-xe (Join-Path $dir 'Fragmentacion\Scripts\1. Fragmentacion_Oracle.sql') 'f1.sql'
foreach ($r in Get-ChildItem (Join-Path $dir 'rman') -Filter *.rcv) { Copy-Script oracle-xe $r.FullName $r.Name }

$sysPdb = "sqlplus -s 'sys/Admin_2026@//localhost:1521/XEPDB1 as sysdba'"
$owner  = "sqlplus -s eventope_fin/EventoPe_Fin2026@//localhost:1521/XEPDB1"
$cdb    = "sqlplus -s '/ as sysdba'"
Invoke-Paso oracle-xe "echo exit | $sysPdb @/tmp/s/01.sql" '01_Base_datos.log'       oracle
Invoke-Paso oracle-xe "echo exit | $owner @/tmp/s/02.sql"  '02_Tablas.log'           oracle
Invoke-Paso oracle-xe "echo exit | $owner @/tmp/s/03.sql"  '03_Indices.log'          oracle
Invoke-Paso oracle-xe "echo exit | $owner @/tmp/s/04.sql"  '04_Procedure_Functions.log' oracle
Invoke-Paso oracle-xe "echo exit | $sysPdb @/tmp/s/05.sql" '05_Usuario.log'          oracle
Invoke-Paso oracle-xe "echo exit | $owner @/tmp/s/06.sql"  '06_Data.log'             oracle
Invoke-Paso oracle-xe "echo exit | $owner @/tmp/s/08.sql"  '08_Pruebas_Autotrace_Usuarios.log' oracle
Invoke-Paso oracle-xe "echo exit | $owner @/tmp/s/f1.sql"  'F1_Fragmentacion_Oracle.log' oracle
Invoke-Paso oracle-xe "echo exit | $cdb @/tmp/s/07.sql"    '07_Backups_RMAN_DataPump_Restore.log' oracle

# Las piezas RMAN pesan GB: se copian solo logs, dump de Data Pump y el listado
Copy-Respaldos oracle-xe /opt/oracle/backup/logs     'oracle\logs'
Copy-Respaldos oracle-xe /opt/oracle/backup/datapump 'oracle\datapump'
Invoke-Paso oracle-xe 'ls -lhR /opt/oracle/backup/rman; du -sh /opt/oracle/backup/rman' '07b_Listado_piezas_RMAN.log' oracle

Write-Titulo 'RESUMEN de indices (ANTES / DESPUES / MEJORA) -> copiar al informe'
Select-String -Path (Join-Path $script:DirEvid '08_Pruebas_Autotrace_Usuarios.log') -Pattern 'IDX_|idx_|MEJORA|Mejora' | Select-Object -Last 12 | ForEach-Object { Write-Host "    $($_.Line)" }
Write-Host "`nListo. Evidencias en: $script:DirEvid" -ForegroundColor Green
