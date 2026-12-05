-- =====================================================================
-- EventoPe | PostgreSQL 16 | 9. Replicacion_verificacion.sql
-- Replicacion fisica ASINCRONICA por streaming: 1 primario + 2 replicas.
-- Ejecutar en el PRIMARIO (pg-primary). Los \! consultan las replicas.
-- =====================================================================
SET search_path TO eventope, public;
\pset footer off

\echo '=== Estado de las replicas vistas desde el primario (sync_state = async) ==='
SELECT application_name, client_addr, state, sync_state,
       sent_lsn, replay_lsn, replay_lag
  FROM pg_stat_replication ORDER BY application_name;

SELECT slot_name, slot_type, active FROM pg_replication_slots ORDER BY 1;

\echo '=== Las replicas estan en modo recuperacion (solo lectura) ==='
\! PGPASSWORD=Admin_2026 psql -h pg-replica1 -U postgres -d eventope -c "SELECT current_setting('cluster_name') AS nodo, pg_is_in_recovery() AS es_replica"
\! PGPASSWORD=Admin_2026 psql -h pg-replica2 -U postgres -d eventope -c "SELECT current_setting('cluster_name') AS nodo, pg_is_in_recovery() AS es_replica"

\echo '=== 1) Escritura en el primario ==='
INSERT INTO usuario (nombres, apellidos, nro_doc, email, fecha_nacimiento, nse, id_region)
VALUES ('Prueba', 'Replicacion', '99999999', 'replica.prueba@correo.eventope.test', '2000-01-01', 'B', 1)
ON CONFLICT DO NOTHING;
SELECT now() AS hora_escritura_primario;

\echo '=== 2) Lectura en las replicas (el dato llega en milisegundos) ==='
\! sleep 1
\! PGPASSWORD=Admin_2026 psql -h pg-replica1 -U postgres -d eventope -c "SELECT id_usuario, nombres, email FROM eventope.usuario WHERE nro_doc = '99999999'"
\! PGPASSWORD=Admin_2026 psql -h pg-replica2 -U postgres -d eventope -c "SELECT id_usuario, nombres, email FROM eventope.usuario WHERE nro_doc = '99999999'"

\echo '=== 3) Intento de escritura en la replica (debe fallar: read-only) ==='
\! PGPASSWORD=Admin_2026 psql -h pg-replica1 -U postgres -d eventope -c "DELETE FROM eventope.usuario WHERE nro_doc = '99999999'" 2>&1

\echo '=== 4) Retardo de replicacion medido en cada replica ==='
\! PGPASSWORD=Admin_2026 psql -h pg-replica1 -U postgres -d eventope -c "SELECT now() - pg_last_xact_replay_timestamp() AS retardo_replica1"
\! PGPASSWORD=Admin_2026 psql -h pg-replica2 -U postgres -d eventope -c "SELECT now() - pg_last_xact_replay_timestamp() AS retardo_replica2"
