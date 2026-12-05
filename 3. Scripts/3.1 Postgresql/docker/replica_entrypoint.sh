#!/usr/bin/env bash
# replica_entrypoint.sh <nombre_slot> <nombre_replica>
# Clona el primario con pg_basebackup (-R crea standby.signal y primary_conninfo)
# y arranca la replica en modo hot standby (solo lectura, asincronica).
set -e
export PGDATA=/var/lib/postgresql/data/pgdata
if [ ! -s "$PGDATA/PG_VERSION" ]; then
  until pg_isready -h pg-primary -p 5432 -U postgres; do
    echo "esperando al primario..."; sleep 3
  done
  sleep 5
  mkdir -p "$PGDATA"
  chown -R postgres:postgres /var/lib/postgresql/data
  gosu postgres pg_basebackup -h pg-primary -U replicator -D "$PGDATA" \
       -R -X stream -S "$1" -P
  chmod 700 "$PGDATA"
fi
exec gosu postgres postgres -c hot_standby=on -c cluster_name="$2"
