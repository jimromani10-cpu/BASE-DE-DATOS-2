#!/usr/bin/env bash
# init-primary.sh : se ejecuta una sola vez al crear el primario
# Crea el usuario de replicacion, los slots y habilita su acceso en pg_hba.conf
set -e
psql -v ON_ERROR_STOP=1 -U postgres <<'SQL'
CREATE ROLE replicator WITH REPLICATION LOGIN PASSWORD 'Repl_2026';
SELECT pg_create_physical_replication_slot('slot_replica1');
SELECT pg_create_physical_replication_slot('slot_replica2');
SQL
echo "host replication replicator all scram-sha-256" >> "$PGDATA/pg_hba.conf"
echo "host replication operador_backup all scram-sha-256" >> "$PGDATA/pg_hba.conf"
