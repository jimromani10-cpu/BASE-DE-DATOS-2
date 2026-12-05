-- =====================================================================
-- EventoPe | Oracle 21c XE | 7. Backups_Restore.sql
-- Se ejecuta DENTRO del contenedor oracle-xe como SYSDBA en la CDB:
--   docker exec oracle-xe sh -c "echo exit | sqlplus -s / as sysdba @/tmp/s/07.sql"
-- Los comandos HOST ejecutan RMAN, expdp e impdp en el mismo contenedor.
--
-- Estrategia (resumen):
--   * Domingo 01:00  : RMAN INCREMENTAL LEVEL 0 + ARCHIVELOG (fisico).
--   * Lunes-Sabado   : RMAN INCREMENTAL LEVEL 1 + ARCHIVELOG.
--   * Cada hora      : RMAN BACKUP ARCHIVELOG (RPO <= 1 h).
--   * Diario 03:00   : expdp del esquema EVENTOPE_FIN (logico).
--   * Retencion      : RECOVERY WINDOW OF 14 DAYS; dumps 14 dias.
--   * Mensual        : PRUEBA DE RESTAURACION -> RESTORE DATABASE VALIDATE
--                      + impdp en el esquema EVENTOPE_RESTORE y conteos.
-- =====================================================================
SET ECHO ON
SET SQLBLANKLINES ON
SET DEFINE OFF
SET LINESIZE 200
SET PAGESIZE 100
WHENEVER SQLERROR CONTINUE

HOST mkdir -p /opt/oracle/backup/rman /opt/oracle/backup/datapump /opt/oracle/backup/logs
HOST date

PROMPT === 1) Modo de archivado actual ===
SELECT log_mode FROM v$database;

PROMPT === 2) Activar ARCHIVELOG (requisito de RMAN en linea) ===
SHUTDOWN IMMEDIATE
STARTUP MOUNT
ALTER DATABASE ARCHIVELOG;
ALTER DATABASE OPEN;
ALTER PLUGGABLE DATABASE ALL OPEN;
SELECT log_mode FROM v$database;
ARCHIVE LOG LIST

PROMPT === 3) Respaldo FISICO con RMAN: nivel 0 + archivelogs ===
HOST rman target / cmdfile=/tmp/s/rman_nivel0.rcv log=/opt/oracle/backup/logs/rman_nivel0.log
HOST tail -n 25 /opt/oracle/backup/logs/rman_nivel0.log

PROMPT === 4) Respaldo FISICO con RMAN: nivel 1 (incremental) ===
HOST rman target / cmdfile=/tmp/s/rman_nivel1.rcv log=/opt/oracle/backup/logs/rman_nivel1.log
HOST tail -n 15 /opt/oracle/backup/logs/rman_nivel1.log

PROMPT === 5) Prueba de restauracion FISICA (no destructiva): RESTORE ... VALIDATE ===
HOST rman target / cmdfile=/tmp/s/rman_validar.rcv log=/opt/oracle/backup/logs/rman_validar.log
HOST tail -n 25 /opt/oracle/backup/logs/rman_validar.log

PROMPT === 6) Respaldo LOGICO con Data Pump (esquema EVENTOPE_FIN) ===
HOST rm -f /opt/oracle/backup/datapump/eventope_fin.dmp /opt/oracle/backup/datapump/expdp_eventope_fin.log
HOST expdp system/Admin_2026@//localhost:1521/XEPDB1 schemas=EVENTOPE_FIN directory=DP_BACKUP dumpfile=eventope_fin.dmp logfile=expdp_eventope_fin.log reuse_dumpfiles=y
HOST tail -n 20 /opt/oracle/backup/datapump/expdp_eventope_fin.log
HOST ls -lh /opt/oracle/backup/datapump

PROMPT === 7) PRUEBA DE RESTAURACION LOGICA: impdp en el esquema EVENTOPE_RESTORE ===
ALTER SESSION SET CONTAINER = XEPDB1;
DROP USER eventope_restore CASCADE;
HOST impdp system/Admin_2026@//localhost:1521/XEPDB1 directory=DP_BACKUP dumpfile=eventope_fin.dmp logfile=impdp_restore.log remap_schema=EVENTOPE_FIN:EVENTOPE_RESTORE
HOST tail -n 15 /opt/oracle/backup/datapump/impdp_restore.log

PROMPT === 8) Comparacion de conteos: produccion vs restaurado ===
SELECT 'PRODUCCION' AS origen,
       (SELECT COUNT(*) FROM eventope_fin.evento_fin)              AS eventos,
       (SELECT COUNT(*) FROM eventope_fin.ventas_conciliadas)      AS ventas,
       (SELECT COUNT(*) FROM eventope_fin.liquidacion_organizador) AS liquidaciones,
       (SELECT COUNT(*) FROM eventope_fin.comprobante_electronico) AS comprobantes,
       (SELECT COUNT(*) FROM eventope_fin.pago_liquidacion)        AS pagos
  FROM dual
UNION ALL
SELECT 'RESTAURADO',
       (SELECT COUNT(*) FROM eventope_restore.evento_fin),
       (SELECT COUNT(*) FROM eventope_restore.ventas_conciliadas),
       (SELECT COUNT(*) FROM eventope_restore.liquidacion_organizador),
       (SELECT COUNT(*) FROM eventope_restore.comprobante_electronico),
       (SELECT COUNT(*) FROM eventope_restore.pago_liquidacion)
  FROM dual;

PROMPT === 9) Catalogo de respaldos RMAN ===
ALTER SESSION SET CONTAINER = CDB$ROOT;
COLUMN input_type FORMAT A15
COLUMN status     FORMAT A12
SELECT session_key, input_type, status,
       TO_CHAR(start_time, 'YYYY-MM-DD HH24:MI:SS') AS inicio,
       TO_CHAR(end_time,   'YYYY-MM-DD HH24:MI:SS') AS fin,
       output_bytes_display AS tamano
  FROM v$rman_backup_job_details
 ORDER BY session_key;
HOST date
PROMPT === FIN: respaldos y restauracion verificados ===
