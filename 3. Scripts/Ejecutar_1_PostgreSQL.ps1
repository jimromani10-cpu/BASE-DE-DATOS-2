# =====================================================================
# EventoPe | Ejecutar_1_PostgreSQL.ps1
# Levanta el entorno (primario + 2 replicas + 2 nodos de fragmentos) y
# ejecuta TODOS los scripts de PostgreSQL en orden. Cada salida queda como
# evidencia en "5. Evidencias\1_PostgreSQL" y los respaldos en "4. Backups\postgresql".
# Uso (desde la carpeta "3. Scripts"):
#   powershell -ExecutionPolicy Bypass -File .\Ejecutar_1_PostgreSQL.ps1
# =====================================================================
. (Join-Path $PSScriptRoot '_comun.ps1')
Initialize-Evidencia '1_PostgreSQL'
$dir = Join-Path $PSScriptRoot '3.1 Postgresql'

Write-Titulo 'docker compose up -d'
docker compose -f (Join-Path $dir 'docker\docker-compose.yml') up -d
Wait-Hasta 'pg-primary acepta conexiones' { docker exec pg-primary pg_isready -U postgres -q 2>$null; $LASTEXITCODE -eq 0 } | Out-Null
foreach ($c in 'pg-replica1', 'pg-replica2', 'pg-nodo-norte', 'pg-nodo-sur') {
  Wait-Hasta "$c acepta conexiones" { docker exec $c pg_isready -U postgres -q 2>$null; $LASTEXITCODE -eq 0 } | Out-Null
}

foreach ($c in 'pg-primary', 'pg-nodo-norte', 'pg-nodo-sur') { Initialize-Contenedor $c }
$mapa = [ordered]@{
  '01.sql' = '1. Base_datos.sql';        '02.sql' = '2. Tablas.sql'
  '03.sql' = '3. Indices.sql';           '04.sql' = '4. Procedure_Functions.sql'
  '05.sql' = '5. Usuario.sql';           '06.sql' = '6. Data.sql'
  '07.sql' = '7. Backups_Restore.sql';   '08.sql' = '8. Pruebas.sql'
  '09.sql' = '9. Replicacion_verificacion.sql'
}
foreach ($k in $mapa.Keys) { Copy-Script pg-primary (Join-Path $dir $mapa[$k]) $k }
$frag = Join-Path $dir 'Fragmentacion\Scripts'
Copy-Script pg-primary    (Join-Path $frag '1. Fragmentacion_horizontal_local.sql') 'f1.sql'
Copy-Script pg-nodo-norte (Join-Path $frag '2. Nodos_remotos.sql') 'f2.sql'
Copy-Script pg-nodo-sur   (Join-Path $frag '2. Nodos_remotos.sql') 'f2.sql'
Copy-Script pg-primary    (Join-Path $frag '3. Coordinador_fragmentacion_distribuida.sql') 'f3.sql'

$psql = 'psql -U postgres -P pager=off -e'
Invoke-Paso pg-primary "$psql -d postgres -f /tmp/s/01.sql" '01_Base_datos.log'
Invoke-Paso pg-primary "$psql -d eventope -f /tmp/s/02.sql" '02_Tablas.log'
Invoke-Paso pg-primary "$psql -d eventope -f /tmp/s/03.sql" '03_Indices.log'
Invoke-Paso pg-primary "$psql -d eventope -f /tmp/s/04.sql" '04_Procedure_Functions.log'
Invoke-Paso pg-primary "$psql -d eventope -f /tmp/s/05.sql" '05_Usuario.log'
Invoke-Paso pg-primary "$psql -d eventope -f /tmp/s/06.sql" '06_Data.log'
Invoke-Paso pg-primary "$psql -d eventope -f /tmp/s/08.sql" '08_Pruebas_Indices_Usuarios.log'
Invoke-Paso pg-primary "$psql -d eventope -f /tmp/s/09.sql" '09_Replicacion_verificacion.log'
Invoke-Paso pg-primary    "$psql -d eventope -f /tmp/s/f1.sql"      'F1_Fragmentacion_horizontal_local.log'
Invoke-Paso pg-nodo-norte "$psql -d eventope_frag -f /tmp/s/f2.sql" 'F2_Nodo_remoto_norte.log'
Invoke-Paso pg-nodo-sur   "$psql -d eventope_frag -f /tmp/s/f2.sql" 'F2_Nodo_remoto_sur.log'
Invoke-Paso pg-primary    "$psql -d eventope -f /tmp/s/f3.sql"      'F3_Coordinador_fragmentacion_distribuida.log'
Invoke-Paso pg-primary "$psql -d eventope -f /tmp/s/07.sql" '07_Backups_Restore.log'

Copy-Respaldos pg-primary /backups/postgresql postgresql

Write-Titulo 'RESUMEN de indices (ANTES / DESPUES / MEJORA) -> copiar al informe'
Select-String -Path (Join-Path $script:DirEvid '08_Pruebas_Indices_Usuarios.log') -Pattern 'idx_|Mejora|mejora' | Select-Object -Last 12 | ForEach-Object { Write-Host "    $($_.Line)" }
Write-Host "`nListo. Evidencias en: $script:DirEvid" -ForegroundColor Green
