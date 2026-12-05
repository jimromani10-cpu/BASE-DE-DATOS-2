# =====================================================================
# EventoPe | Ejecutar_ETL.ps1  (HOST) - demostracion del ETL PostgreSQL -> Oracle
# No requiere Python en Windows: usa un contenedor python:3.12-slim que se
# conecta a los puertos publicados (5434 replica 2, 1521 Oracle).
# Pasos: 1) nueva compra en el primario  2) ETL  3) ETL otra vez (idempotente)
# =====================================================================
$ErrorActionPreference = 'Continue'
Write-Output '=== 1) Nueva compra en PostgreSQL (primario) con sp_registrar_compra ==='
docker exec pg-primary psql -U postgres -d eventope -c "CALL eventope.sp_registrar_compra(1, 1, 2, 'YAPE', NULL);"
Start-Sleep -Seconds 3   # la replica asincronica recibe la transaccion

$run = 'pip install -q --disable-pip-version-check --root-user-action=ignore psycopg2-binary oracledb && python /app/etl_pg_to_oracle.py'
Write-Output '=== 2) Ejecucion del ETL (carga incremental) ==='
docker run --rm -e DB_HOST=host.docker.internal -v "${PSScriptRoot}:/app" python:3.12-slim sh -c $run
Write-Output '=== 3) Segunda ejecucion: no debe cargar nada nuevo (marca de agua) ==='
docker run --rm -e DB_HOST=host.docker.internal -v "${PSScriptRoot}:/app" python:3.12-slim sh -c $run
