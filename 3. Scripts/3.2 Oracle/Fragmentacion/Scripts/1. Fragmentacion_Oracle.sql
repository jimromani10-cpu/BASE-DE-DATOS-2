-- =====================================================================
-- EventoPe | Oracle 21c XE | Fragmentacion\Scripts\1. Fragmentacion_Oracle.sql
-- (conectar como EVENTOPE_FIN)
-- F-A) ventas_conciliadas : horizontal LIST (macro_region)
--      p_lima -> TS_EVENTOPE_LIMA ; p_norte/p_sur/p_centro -> TS_EVENTOPE_REGIONES
--      Criterio: la liquidacion y los reportes de tesoreria se hacen por region.
-- F-B) comprobante_electronico : horizontal RANGE (fecha_emision) INTERVAL 1 mes
--      Criterio: SUNAT y contabilidad consultan por periodo mensual; los meses
--      cerrados pueden comprimirse o archivarse sin tocar el mes en curso.
-- =====================================================================
SET ECHO ON
SET SQLBLANKLINES ON
SET LINESIZE 200
SET PAGESIZE 100
COLUMN table_name     FORMAT A25
COLUMN partition_name FORMAT A12
COLUMN high_value     FORMAT A45
COLUMN tablespace_name FORMAT A22
COLUMN plan_table_output FORMAT A150

PROMPT === 1) Tablas fragmentadas y tipo de fragmentacion ===
SELECT table_name, partitioning_type, interval, partition_count
  FROM user_part_tables ORDER BY table_name;

EXEC DBMS_STATS.GATHER_TABLE_STATS(USER, 'VENTAS_CONCILIADAS')
EXEC DBMS_STATS.GATHER_TABLE_STATS(USER, 'COMPROBANTE_ELECTRONICO')

PROMPT === 2) Fragmentos de VENTAS_CONCILIADAS (LIST) y su ubicacion fisica ===
SELECT partition_name, high_value, tablespace_name, num_rows
  FROM user_tab_partitions
 WHERE table_name = 'VENTAS_CONCILIADAS'
 ORDER BY partition_position;

SELECT macro_region, COUNT(*) AS filas, SUM(monto_bruto) AS monto
  FROM ventas_conciliadas GROUP BY macro_region ORDER BY 1;

PROMPT === 3) Fragmentos de COMPROBANTE_ELECTRONICO (RANGE INTERVAL mensual) ===
SELECT partition_name, high_value, num_rows, interval
  FROM user_tab_partitions
 WHERE table_name = 'COMPROBANTE_ELECTRONICO'
 ORDER BY partition_position;

PROMPT === 4) Acceso directo a un fragmento ===
SELECT COUNT(*) AS filas_p_lima FROM ventas_conciliadas PARTITION (p_lima);
SELECT COUNT(*) AS filas_octubre FROM comprobante_electronico PARTITION FOR (DATE '2026-10-15');

PROMPT === 5) Poda de particiones: PARTITION LIST SINGLE ===
EXPLAIN PLAN FOR
SELECT SUM(monto_bruto) FROM ventas_conciliadas WHERE macro_region = 'SUR';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +PARTITION'));

PROMPT === 6) Poda de particiones: PARTITION RANGE SINGLE (solo octubre) ===
EXPLAIN PLAN FOR
SELECT COUNT(*) FROM comprobante_electronico
 WHERE fecha_emision >= DATE '2026-10-01' AND fecha_emision < DATE '2026-11-01';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +PARTITION'));

PROMPT === 7) Creacion automatica de un fragmento nuevo (INTERVAL) ===
SELECT COUNT(*) AS particiones_antes FROM user_tab_partitions WHERE table_name = 'COMPROBANTE_ELECTRONICO';
INSERT INTO comprobante_electronico
  (tipo_comprobante, serie, correlativo, fecha_emision, id_organizador, base_imponible, igv, total, estado_sunat)
VALUES ('01', 'F001', 999999, DATE '2027-03-10', 1, 100, 18, 118, 'PENDIENTE');
COMMIT;
SELECT COUNT(*) AS particiones_despues FROM user_tab_partitions WHERE table_name = 'COMPROBANTE_ELECTRONICO';
SELECT partition_name, high_value FROM user_tab_partitions
 WHERE table_name = 'COMPROBANTE_ELECTRONICO' AND partition_position = (
       SELECT MAX(partition_position) FROM user_tab_partitions WHERE table_name = 'COMPROBANTE_ELECTRONICO');
DELETE FROM comprobante_electronico WHERE correlativo = 999999 AND serie = 'F001';
COMMIT;

PROMPT === 8) Completitud: la suma de fragmentos = total de la tabla ===
SELECT (SELECT COUNT(*) FROM ventas_conciliadas) AS total,
       (SELECT COUNT(*) FROM ventas_conciliadas PARTITION (p_lima))
     + (SELECT COUNT(*) FROM ventas_conciliadas PARTITION (p_norte))
     + (SELECT COUNT(*) FROM ventas_conciliadas PARTITION (p_sur))
     + (SELECT COUNT(*) FROM ventas_conciliadas PARTITION (p_centro))
     + (SELECT COUNT(*) FROM ventas_conciliadas PARTITION (p_otros)) AS suma_fragmentos
  FROM dual;
