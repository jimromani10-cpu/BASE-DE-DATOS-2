# =====================================================================
# EventoPe | Hadoop | 2. Cargar_HDFS_MapReduce.ps1   (se ejecuta en el HOST)
# Copia los extractos de "1. Exportar_fuentes.ps1" al contenedor namenode,
# los sube a HDFS y ejecuta los trabajos MapReduce (Hadoop Streaming).
# Requiere: docker compose up -d en "3.5 Hadoop\docker".
# Interfaces web: HDFS http://localhost:9870  |  YARN http://localhost:8088
# =====================================================================
$ErrorActionPreference = 'Continue'
$base = (Resolve-Path (Join-Path $PSScriptRoot '..\datalake_local')).Path
docker exec -u root namenode sh -c "rm -rf /tmp/datalake /tmp/mr && mkdir -p /tmp/mr"
docker cp "$base" namenode:/tmp/datalake
foreach ($f in 'mapper.sh', 'reducer.sh', 'hdfs_carga_mapreduce.sh') {
  # se fuerzan finales de linea LF por si el repositorio se clono en Windows
  $txt = [IO.File]::ReadAllText((Join-Path $PSScriptRoot $f)).Replace("`r`n", "`n")
  $tmp = Join-Path $env:TEMP $f
  [IO.File]::WriteAllText($tmp, $txt)
  docker cp $tmp "namenode:/tmp/mr/$f"
}
docker exec -u root namenode sh -c "chmod -R a+rX /tmp/datalake /tmp/mr"
docker exec namenode bash /tmp/mr/hdfs_carga_mapreduce.sh
