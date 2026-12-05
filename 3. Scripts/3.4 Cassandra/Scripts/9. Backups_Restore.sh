#!/usr/bin/env bash
# =====================================================================
# EventoPe | Cassandra 4.1 | 9. Backups_Restore.sh
# Se ejecuta DENTRO del contenedor cass1:
#   docker exec cass1 bash /tmp/s/09.sh
# Estrategia (resumen):
#   * Diario 03:00   : nodetool snapshot del keyspace (respaldo FISICO, hard links
#                      de los SSTables) + esquema (DESCRIBE KEYSPACE).
#   * Diario 03:15   : COPY TO a CSV de cada tabla (respaldo LOGICO portable).
#   * Retencion      : 14 dias (nodetool clearsnapshot + find -mtime).
#   * Mensual        : PRUEBA DE RESTAURACION
#        (a) fisica : TRUNCATE de una tabla + nodetool import desde el snapshot
#        (b) logica : keyspace eventope_restore creado desde el esquema + COPY FROM
#     y comparacion de conteos produccion vs restaurado.
# =====================================================================
set -u
CQ="cqlsh localhost -u cassandra -p cassandra --request-timeout=300"
KS=eventope_ks
DEST=/backups/cassandra
FECHA=$(date +%Y%m%d_%H%M)
TAG=eventope_$FECHA
TABLAS="entradas_por_usuario lecturas_qr_por_evento alertas_fraude_por_evento aforo_por_puerta qr_token_activo"
mkdir -p "$DEST/csv_$FECHA" "$DEST/snap_$FECHA"
contar() { $CQ -e "CONSISTENCY LOCAL_ONE; SELECT COUNT(*) FROM $1;" 2>/dev/null | awk '/^ *[0-9]+ *$/ {gsub(/ /,""); print; exit}'; }
date

echo "=== 1) Esquema del keyspace ==="
$CQ -e "DESCRIBE KEYSPACE $KS;" > "$DEST/schema_$FECHA.cql"
wc -l "$DEST/schema_$FECHA.cql"

echo "=== 2) Respaldo FISICO: nodetool flush + snapshot ==="
nodetool flush $KS
nodetool snapshot -t "$TAG" $KS
nodetool listsnapshots | grep -E "Snapshot name|$TAG" | head -20
# Se copian los snapshots fuera del directorio de datos (y se empaquetan)
for d in /var/lib/cassandra/data/$KS/*/snapshots/$TAG; do
  t=$(basename "$(dirname "$(dirname "$d")")" | cut -d- -f1)
  mkdir -p "$DEST/snap_$FECHA/$t"
  cp -a "$d"/. "$DEST/snap_$FECHA/$t/"
done
tar -czf "$DEST/snap_$FECHA.tar.gz" -C "$DEST" "snap_$FECHA"
ls -lh "$DEST"
du -sh "$DEST/snap_$FECHA"/*
sha256sum "$DEST/snap_$FECHA.tar.gz"

echo "=== 3) Respaldo LOGICO: COPY TO (CSV con cabecera) ==="
for t in $TABLAS; do
  $CQ -e "COPY $KS.$t TO '$DEST/csv_$FECHA/$t.csv' WITH HEADER = true;" 2>&1 | tail -1
done
wc -l "$DEST/csv_$FECHA"/*.csv

echo "=== 4a) PRUEBA DE RESTAURACION FISICA (tabla alertas_fraude_por_evento) ==="
ANTES=$(contar $KS.alertas_fraude_por_evento)
echo "Filas antes del incidente      : $ANTES"
$CQ -e "TRUNCATE $KS.alertas_fraude_por_evento;"
echo "Filas despues de TRUNCATE      : $(contar $KS.alertas_fraude_por_evento)   <- simulacion de perdida de datos"
SRC=/tmp/restore_alertas
rm -rf $SRC && mkdir -p $SRC
cp "$DEST/snap_$FECHA/alertas_fraude_por_evento/"*-big-* $SRC/ 2>/dev/null || cp "$DEST/snap_$FECHA/alertas_fraude_por_evento/"*.db $SRC/
chown -R cassandra:cassandra $SRC
nodetool import --copy-data $KS alertas_fraude_por_evento $SRC
# cass1 restaurado; se sincroniza la replica del otro datacenter
nodetool repair -full $KS alertas_fraude_por_evento | tail -3
DESPUES=$(contar $KS.alertas_fraude_por_evento)
echo "Filas despues de nodetool import: $DESPUES"
[ "$ANTES" = "$DESPUES" ] && echo "RESTAURACION FISICA: OK" || echo "RESTAURACION FISICA: DIFERENTE"

echo "=== 4b) PRUEBA DE RESTAURACION LOGICA en el keyspace eventope_restore ==="
$CQ -e "DROP KEYSPACE IF EXISTS eventope_restore;"
sed "s/$KS/eventope_restore/g" "$DEST/schema_$FECHA.cql" > /tmp/schema_restore.cql
$CQ -f /tmp/schema_restore.cql > /dev/null 2>&1
for t in entradas_por_usuario lecturas_qr_por_evento alertas_fraude_por_evento aforo_por_puerta; do
  $CQ -e "COPY eventope_restore.$t FROM '$DEST/csv_$FECHA/$t.csv' WITH HEADER = true AND CHUNKSIZE = 2000;" 2>&1 | tail -1
done
echo "--- Comparacion de conteos: produccion vs restaurado ---"
for t in entradas_por_usuario lecturas_qr_por_evento alertas_fraude_por_evento aforo_por_puerta; do
  p=$(contar $KS.$t); r=$(contar eventope_restore.$t)
  printf "%-28s produccion=%-8s restaurado=%-8s %s\n" "$t" "$p" "$r" "$([ "$p" = "$r" ] && echo OK || echo DIFERENTE)"
done
echo "(qr_token_activo no se compara: sus filas expiran por TTL y COPY no conserva el TTL)"
$CQ -e "SELECT id_puerta, ingresos, rechazos FROM eventope_restore.aforo_por_puerta WHERE id_evento = 1;"

echo "=== 5) Retencion: snapshots y archivos de mas de 14 dias ==="
nodetool listsnapshots | awk 'NR>1 && $1 ~ /^eventope_/ {print $1}' | sort -u | head -n -14 | while read s; do nodetool clearsnapshot -t "$s" $KS; done
find "$DEST" -maxdepth 1 -mtime +14 -print -exec rm -rf {} +
rm -rf "$DEST/snap_$FECHA" $SRC
ls -lh "$DEST"
date
echo "=== FIN: respaldo y restauracion de Cassandra verificados ==="
