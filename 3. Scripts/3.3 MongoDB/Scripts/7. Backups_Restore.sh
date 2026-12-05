#!/usr/bin/env bash
# =====================================================================
# EventoPe | MongoDB 7.0 | 7. Backups_Restore.sh
# Se ejecuta DENTRO del contenedor mongo1:
#   docker exec mongo1 bash /tmp/s/07.sh
# Estrategia (resumen):
#   * Diario 02:30   : mongodump de la base eventope_nosql (--gzip) desde un SECUNDARIO.
#   * Domingo 01:00  : mongodump completo con --oplog (copia consistente en el tiempo).
#   * Retencion      : 14 dias.
#   * Mensual        : PRUEBA DE RESTAURACION en eventope_restore y comparacion de conteos.
# =====================================================================
set -u
URI="mongodb://admin:Admin_2026@mongo1:27017,mongo2:27017,mongo3:27017/?replicaSet=rs0&authSource=admin"
URI_SEC="mongodb://admin:Admin_2026@mongo1:27017,mongo2:27017,mongo3:27017/?replicaSet=rs0&authSource=admin&readPreference=secondary"
DEST=/backups/mongodb
FECHA=$(date +%Y%m%d_%H%M)
mkdir -p "$DEST"
date

echo "=== 1) Respaldo LOGICO de la base eventope_nosql (desde un secundario) ==="
mongodump --uri="$URI_SEC" --db=eventope_nosql --gzip --archive="$DEST/eventope_nosql_$FECHA.archive.gz" 2>&1 | tail -n 8
cp "$DEST/eventope_nosql_$FECHA.archive.gz" "$DEST/eventope_nosql_ultimo.archive.gz"

echo "=== 2) Respaldo COMPLETO consistente con --oplog ==="
mongodump --uri="$URI" --oplog --gzip --out="$DEST/full_$FECHA" 2>&1 | tail -n 8
ls -lh "$DEST"
du -sh "$DEST/full_$FECHA"
sha256sum "$DEST/eventope_nosql_ultimo.archive.gz"

echo "=== 3) PRUEBA DE RESTAURACION en la base eventope_restore ==="
mongosh "$URI" --quiet --eval "db.getSiblingDB('eventope_restore').dropDatabase()"
mongorestore --uri="$URI" --gzip --archive="$DEST/eventope_nosql_ultimo.archive.gz" \
  --nsFrom='eventope_nosql.*' --nsTo='eventope_restore.*' --drop 2>&1 | tail -n 6

echo "=== 4) Comparacion de conteos: produccion vs restaurada ==="
mongosh "$URI" --quiet --eval '
  ["eventos_catalogo","perfiles_asistente","resenas_evento","telemetria_puerta"].forEach(c => {
    const p = db.getSiblingDB("eventope_nosql").getCollection(c).countDocuments({});
    const r = db.getSiblingDB("eventope_restore").getCollection(c).countDocuments({});
    print(c.padEnd(22) + " produccion=" + p + "  restaurada=" + r + "  " + (p === r ? "OK" : "DIFERENTE"));
  });
  print("Indices restaurados en eventos_catalogo: " +
        db.getSiblingDB("eventope_restore").eventos_catalogo.getIndexes().map(i => i.name).join(", "));'

echo "=== 5) Retencion: se eliminan respaldos de mas de 14 dias ==="
find "$DEST" -maxdepth 1 -name 'eventope_nosql_2*' -mtime +14 -print -delete
date
echo "=== FIN: respaldo y restauracion de MongoDB verificados ==="
