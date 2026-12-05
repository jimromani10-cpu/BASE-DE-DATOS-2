# =====================================================================
# EventoPe | Hadoop | 1. Exportar_fuentes.ps1   (se ejecuta en el HOST)
# Extrae datos de las 4 bases (PostgreSQL, Oracle, MongoDB, Cassandra) a CSV/JSON.
#   raw\<motor>\      : extractos de tablas/colecciones completas
#   curated\accesos\  : origen,resultado,latencia_ms   (PostgreSQL, MongoDB, Cassandra)
#   curated\ventas\   : origen,macro_region,monto       (PostgreSQL, Oracle)
# Requiere los contenedores pg-primary, oracle-xe, mongo1 y cass1 encendidos
# y los scripts de cada motor ya ejecutados.
# =====================================================================
$ErrorActionPreference = 'Continue'
$base = Join-Path $PSScriptRoot '..\datalake_local'
foreach ($d in 'raw\postgresql','raw\oracle','raw\mongodb','raw\cassandra','curated\accesos','curated\ventas') {
  New-Item -ItemType Directory -Force (Join-Path $base $d) | Out-Null
}
function Copy-Out($contenedor, $origen, $destinoRel) {
  docker cp "${contenedor}:$origen" (Join-Path $base $destinoRel)
}
Get-Date

# ---------------- PostgreSQL (pg-primary) ----------------
Write-Output '=== PostgreSQL ==='
docker exec pg-primary sh -c "mkdir -p /tmp/exp && chmod 777 /tmp/exp"
$pg = @(
  "\copy (SELECT id_evento, nombre, categoria, fecha_inicio, estado, comision_pct FROM eventope.evento_cultural) TO '/tmp/exp/pg_evento_cultural.csv' CSV HEADER",
  "\copy (SELECT id_transaccion, macro_region, id_usuario, id_evento, fecha_compra, total, medio_pago, estado FROM eventope.transaccion_compra) TO '/tmp/exp/pg_transaccion_compra.csv' CSV HEADER",
  "\copy (SELECT 'postgresql', resultado, 0 FROM eventope.control_acceso_puerta) TO '/tmp/exp/pg_accesos.csv' CSV",
  "\copy (SELECT 'postgresql', macro_region, total FROM eventope.transaccion_compra WHERE estado = 'PAGADA') TO '/tmp/exp/pg_ventas.csv' CSV"
)
foreach ($c in $pg) { docker exec pg-primary psql -U postgres -d eventope -c $c }
Copy-Out pg-primary /tmp/exp/pg_evento_cultural.csv    'raw\postgresql\evento_cultural.csv'
Copy-Out pg-primary /tmp/exp/pg_transaccion_compra.csv 'raw\postgresql\transaccion_compra.csv'
Copy-Out pg-primary /tmp/exp/pg_accesos.csv            'curated\accesos\postgresql_accesos.csv'
Copy-Out pg-primary /tmp/exp/pg_ventas.csv             'curated\ventas\postgresql_ventas.csv'

# ---------------- Oracle (oracle-xe) ----------------
Write-Output '=== Oracle ==='
$oraSql = @'
SET MARKUP CSV ON QUOTE OFF
SET FEEDBACK OFF TERMOUT OFF TRIMSPOOL ON VERIFY OFF
SET PAGESIZE 0 HEADING OFF
SPOOL /tmp/exp/ora_ventas.csv
SELECT 'oracle', macro_region, TO_CHAR(monto_bruto, 'FM9999999990.00') FROM ventas_conciliadas;
SPOOL OFF
SET PAGESIZE 50000 HEADING ON
SPOOL /tmp/exp/ora_liquidacion_organizador.csv
SELECT * FROM liquidacion_organizador;
SPOOL OFF
SPOOL /tmp/exp/ora_comprobante_electronico.csv
SELECT * FROM comprobante_electronico;
SPOOL OFF
EXIT
'@
$tmpSql = Join-Path $env:TEMP 'eventope_ora_export.sql'
[IO.File]::WriteAllText($tmpSql, $oraSql.Replace("`r`n", "`n"))
docker exec -u oracle oracle-xe sh -c "mkdir -p /tmp/exp"
docker cp $tmpSql oracle-xe:/tmp/exp/export.sql
docker exec -u oracle oracle-xe sh -c "sqlplus -s eventope_fin/EventoPe_Fin2026@//localhost:1521/XEPDB1 @/tmp/exp/export.sql"
Copy-Out oracle-xe /tmp/exp/ora_liquidacion_organizador.csv  'raw\oracle\liquidacion_organizador.csv'
Copy-Out oracle-xe /tmp/exp/ora_comprobante_electronico.csv  'raw\oracle\comprobante_electronico.csv'
Copy-Out oracle-xe /tmp/exp/ora_ventas.csv                   'curated\ventas\oracle_ventas.csv'

# ---------------- MongoDB (mongo1) ----------------
Write-Output '=== MongoDB ==='
$uri = 'mongodb://admin:Admin_2026@mongo1:27017/?authSource=admin&replicaSet=rs0'
docker exec mongo1 sh -c "mkdir -p /tmp/exp && mongoexport --uri='$uri' --db=eventope_nosql --collection=eventos_catalogo --type=json -o /tmp/exp/mongo_eventos_catalogo.json && mongoexport --uri='$uri' --db=eventope_nosql --collection=resenas_evento --type=json -o /tmp/exp/mongo_resenas_evento.json && mongoexport --uri='$uri' --db=eventope_nosql --collection=telemetria_puerta --type=csv --fields=resultado,latencia_ms --noHeaderLine -o /tmp/exp/m.csv && sed 's/^/mongodb,/' /tmp/exp/m.csv > /tmp/exp/mongo_accesos.csv"
Copy-Out mongo1 /tmp/exp/mongo_eventos_catalogo.json 'raw\mongodb\eventos_catalogo.json'
Copy-Out mongo1 /tmp/exp/mongo_resenas_evento.json   'raw\mongodb\resenas_evento.json'
Copy-Out mongo1 /tmp/exp/mongo_accesos.csv           'curated\accesos\mongodb_accesos.csv'

# ---------------- Cassandra (cass1) ----------------
Write-Output '=== Cassandra ==='
$cassSh = @'
CQ="cqlsh localhost -u dba_eventope -p DbaCass_2026 --request-timeout=300"
$CQ -e "COPY eventope_ks.entradas_por_usuario TO '/tmp/exp/cass_entradas_por_usuario.csv' WITH HEADER = true;"
$CQ -e "COPY eventope_ks.alertas_fraude_por_evento TO '/tmp/exp/cass_alertas_fraude.csv' WITH HEADER = true;"
$CQ -e "COPY eventope_ks.lecturas_qr_por_evento (resultado, latencia_ms) TO '/tmp/exp/c.csv';"
sed 's/^/cassandra,/' /tmp/exp/c.csv > /tmp/exp/cass_accesos.csv
'@
$tmpSh = Join-Path $env:TEMP 'eventope_cass_export.sh'
[IO.File]::WriteAllText($tmpSh, $cassSh.Replace("`r`n", "`n"))
docker exec cass1 mkdir -p /tmp/exp
docker cp $tmpSh cass1:/tmp/exp/export.sh
docker exec cass1 bash /tmp/exp/export.sh
Copy-Out cass1 /tmp/exp/cass_entradas_por_usuario.csv 'raw\cassandra\entradas_por_usuario.csv'
Copy-Out cass1 /tmp/exp/cass_alertas_fraude.csv       'raw\cassandra\alertas_fraude_por_evento.csv'
Copy-Out cass1 /tmp/exp/cass_accesos.csv              'curated\accesos\cassandra_accesos.csv'

Write-Output '=== Archivos exportados ==='
Get-ChildItem -Recurse -File $base | Select-Object @{n='Archivo';e={$_.FullName.Substring((Resolve-Path $base).Path.Length + 1)}}, @{n='KB';e={[math]::Round($_.Length / 1KB, 1)}} | Format-Table -AutoSize | Out-String -Width 200
Get-Date
