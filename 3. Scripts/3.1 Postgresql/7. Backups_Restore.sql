-- =====================================================================
-- EventoPe | PostgreSQL 16 | 7. Backups_Restore.sql
-- Se ejecuta con psql DENTRO del contenedor pg-primary; los comandos \!
-- llaman a pg_dump / pg_basebackup / pg_restore en el mismo contenedor:
--   docker exec pg-primary psql -U postgres -d eventope -f /tmp/s/07.sql
-- (el runner "run_postgresql.ps1" lo hace y guarda el log como evidencia)
--
-- Estrategia (resumen):
--   * Diario 02:00  : pg_dump -Fc (logico, comprimido) desde la replica 1.
--   * Domingo 01:30 : pg_basebackup -Ft -z -X stream (fisico, base para PITR).
--   * Continuo      : archivado de WAL cada 5 min (RPO <= 5 min).
--   * Retencion     : 14 dias de logicos, 4 semanas de fisicos.
--   * Mensual       : PRUEBA DE RESTAURACION en la base eventope_restore
--                     comparando conteos con produccion (este script).
-- =====================================================================
\set ON_ERROR_STOP on
\timing on

\echo '=== 1) Preparar carpeta de respaldos ==='
\! mkdir -p /backups/postgresql && date

\echo '=== 2) Respaldo LOGICO con pg_dump (formato custom, compresion 6) ==='
\! pg_dump -U postgres -d eventope -Fc -Z 6 -v -f /backups/postgresql/eventope_full.dump 2>&1 | tail -n 5
\! cp /backups/postgresql/eventope_full.dump /backups/postgresql/eventope_$(date +%Y%m%d_%H%M).dump
\! sha256sum /backups/postgresql/eventope_full.dump > /backups/postgresql/eventope_full.sha256 && cat /backups/postgresql/eventope_full.sha256
\! ls -lh /backups/postgresql

\echo '=== 3) Respaldo de objetos globales (roles y permisos) ==='
\! pg_dumpall -U postgres --globals-only -f /backups/postgresql/globales.sql && wc -l /backups/postgresql/globales.sql

\echo '=== 4) Respaldo FISICO con pg_basebackup (usuario replicator) ==='
\! rm -rf /backups/postgresql/base_actual
\! PGPASSWORD=Repl_2026 pg_basebackup -h localhost -U replicator -D /backups/postgresql/base_actual -Ft -z -X stream -c fast -P -v 2>&1 | tail -n 6
\! ls -lh /backups/postgresql/base_actual

\echo '=== 5) Verificacion de integridad del dump (lista de objetos) ==='
\! pg_restore -l /backups/postgresql/eventope_full.dump | grep -c "TABLE DATA" | xargs echo "Tablas con datos en el dump:"

\echo '=== 6) PRUEBA DE RESTAURACION en una base nueva: eventope_restore ==='
DROP DATABASE IF EXISTS eventope_restore WITH (FORCE);
CREATE DATABASE eventope_restore TEMPLATE template0 ENCODING 'UTF8';
\! pg_restore -U postgres -d eventope_restore --no-owner -j 2 /backups/postgresql/eventope_full.dump && echo "[OK] restauracion terminada"

\echo '=== 7) Comparacion de conteos: produccion vs restaurada ==='
SELECT 'PRODUCCION' AS origen,
       (SELECT count(*) FROM eventope.usuario)               AS usuarios,
       (SELECT count(*) FROM eventope.evento_cultural)       AS eventos,
       (SELECT count(*) FROM eventope.transaccion_compra)    AS transacciones,
       (SELECT count(*) FROM eventope.entrada_digital)       AS entradas,
       (SELECT count(*) FROM eventope.control_acceso_puerta) AS accesos;

\connect eventope_restore
SELECT 'RESTAURADA' AS origen,
       (SELECT count(*) FROM eventope.usuario)               AS usuarios,
       (SELECT count(*) FROM eventope.evento_cultural)       AS eventos,
       (SELECT count(*) FROM eventope.transaccion_compra)    AS transacciones,
       (SELECT count(*) FROM eventope.entrada_digital)       AS entradas,
       (SELECT count(*) FROM eventope.control_acceso_puerta) AS accesos;

-- Los fragmentos tambien se restauran
SELECT tableoid::regclass AS fragmento, count(*) AS filas
  FROM eventope.transaccion_compra GROUP BY 1 ORDER BY 1;

\connect eventope
\echo '=== FIN: respaldo y restauracion verificados ==='

-- ---------------------------------------------------------------------
-- Recuperacion a un punto en el tiempo (PITR) - procedimiento documentado
--  1. Detener el servidor y restaurar base_actual/base.tar.gz en $PGDATA
--  2. En postgresql.auto.conf:
--       restore_command      = 'cp /var/lib/postgresql/data/wal_archive/%f %p'
--       recovery_target_time = '2026-12-15 19:45:00-05'
--  3. touch $PGDATA/recovery.signal  y arrancar PostgreSQL
-- ---------------------------------------------------------------------
