-- =====================================================================
-- EventoPe | Oracle 21c XE | 8. Pruebas.sql   (conectar como EVENTOPE_FIN)
-- Evidencias: procedimientos, usuarios e INDICES con SET AUTOTRACE ON,
-- SET TIMING ON y tiempo promedio ANTES / DESPUES / MEJORA %.
--   sqlplus eventope_fin/EventoPe_Fin2026@//localhost:1521/XEPDB1 @"8. Pruebas.sql"
-- =====================================================================
SET ECHO ON
SET SQLBLANKLINES ON
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100
WHENEVER SQLERROR CONTINUE

PROMPT ################ 1. PROCEDIMIENTOS Y FUNCIONES ################
PROMPT --- Integrante 1: fn_calcular_comision (un monto por tramo)
SELECT fn_calcular_comision(30000)  AS tramo_5pct,
       fn_calcular_comision(120000) AS tramo_4pct,
       fn_calcular_comision(250000) AS tramo_3pct
  FROM dual;
PROMPT --- Caso de error: monto negativo (se espera ORA-20001)
SELECT fn_calcular_comision(-10) FROM dual;

PROMPT --- Integrante 2: sp_generar_liquidacion (organizador 1, evento 1)
VAR v_liq NUMBER
EXEC sp_generar_liquidacion(1, 1, :v_liq)
PRINT v_liq
SELECT id_liquidacion, monto_bruto, comision, igv_comision, monto_neto, estado
  FROM liquidacion_organizador WHERE id_liquidacion = :v_liq;
PROMPT --- Caso de error: segunda ejecucion sin ventas pendientes (ORA-20010)
VAR v_liq_err NUMBER
EXEC sp_generar_liquidacion(1, 1, :v_liq_err)

PROMPT --- Integrante 3: sp_emitir_comprobante sobre la liquidacion anterior
VAR v_comp NUMBER
EXEC sp_emitir_comprobante(:v_liq, :v_comp)
SELECT tipo_comprobante, serie, correlativo, fecha_emision, base_imponible, igv, total, estado_sunat
  FROM comprobante_electronico WHERE id_comprobante = :v_comp;
SELECT estado FROM liquidacion_organizador WHERE id_liquidacion = :v_liq;
PROMPT --- Caso de error: emitir otra vez (ORA-20020)
VAR v_comp_err NUMBER
EXEC sp_emitir_comprobante(:v_liq, :v_comp_err)

PROMPT --- Integrante 4: sp_registrar_pago_liquidacion
VAR v_pago NUMBER
EXEC sp_registrar_pago_liquidacion(:v_liq, 1, 'OP-PRUEBA-0001', :v_pago)
SELECT p.id_pago, p.monto, p.nro_operacion, l.estado, l.fecha_pago
  FROM pago_liquidacion p JOIN liquidacion_organizador l ON l.id_liquidacion = p.id_liquidacion
 WHERE p.id_pago = :v_pago;
PROMPT --- Caso de error: cuenta de otro organizador (ORA-20031)
VAR v_liq2 NUMBER
VAR v_comp2 NUMBER
VAR v_pago2 NUMBER
EXEC sp_generar_liquidacion(2, 2, :v_liq2)
EXEC sp_emitir_comprobante(:v_liq2, :v_comp2)
EXEC sp_registrar_pago_liquidacion(:v_liq2, 1, 'OP-PRUEBA-0002', :v_pago2)

PROMPT ################ 2. USUARIOS: inicio de sesion y privilegios ################
CONNECT usr_etl_carga/"Etl_Carga2026"@//localhost:1521/XEPDB1
SELECT USER AS usuario_conectado, COUNT(*) AS ventas FROM eventope_fin.ventas_conciliadas;
PROMPT --- Debe fallar (ORA-01031 / ORA-00942): el ETL no ve pagos
SELECT COUNT(*) FROM eventope_fin.pago_liquidacion;

CONNECT usr_liquidaciones/"Liquida_2026"@//localhost:1521/XEPDB1
SELECT USER AS usuario_conectado, eventope_fin.fn_calcular_comision(80000) AS comision FROM dual;
PROMPT --- Debe fallar: no puede borrar ventas
DELETE FROM eventope_fin.ventas_conciliadas WHERE ROWNUM = 1;

CONNECT usr_facturacion/"Factura_2026"@//localhost:1521/XEPDB1
SELECT USER AS usuario_conectado, COUNT(*) AS comprobantes FROM eventope_fin.comprobante_electronico;
PROMPT --- Debe fallar: no puede registrar pagos
VAR v_x NUMBER
EXEC eventope_fin.sp_registrar_pago_liquidacion(1, 1, 'NO-PERMITIDO', :v_x)

CONNECT usr_tesoreria/"Tesoreria_2026"@//localhost:1521/XEPDB1
SELECT USER AS usuario_conectado, COUNT(*) AS pagos, SUM(monto) AS total_pagado FROM eventope_fin.pago_liquidacion;
PROMPT --- Debe fallar: no puede modificar comisiones
UPDATE eventope_fin.plan_comision SET porcentaje = 3;

CONNECT eventope_fin/"EventoPe_Fin2026"@//localhost:1521/XEPDB1
SET SERVEROUTPUT ON SIZE UNLIMITED

PROMPT ################ 3. INDICES: ANTES vs DESPUES ################
WHENEVER SQLERROR CONTINUE
DROP TABLE demo_indice_resultado PURGE;
CREATE TABLE demo_indice_resultado (
  indice     VARCHAR2(40) PRIMARY KEY,
  autor      VARCHAR2(60) NOT NULL,
  ms_antes   NUMBER(12,3),
  ms_despues NUMBER(12,3),
  mejora_pct NUMBER(6,2),
  medido_en  DATE DEFAULT SYSDATE
);

-- Ejecuta la consulta p_rep veces (tras 3 de calentamiento) y devuelve el promedio en ms
CREATE OR REPLACE FUNCTION fn_medir_consulta (p_sql IN VARCHAR2, p_rep IN NUMBER DEFAULT 30)
RETURN NUMBER
IS
  v_ini  TIMESTAMP WITH TIME ZONE;
  v_dur  INTERVAL DAY TO SECOND;
  PROCEDURE ejecutar IS
    v_cur  INTEGER;
    v_rows INTEGER;
  BEGIN
    v_cur := DBMS_SQL.OPEN_CURSOR;
    DBMS_SQL.PARSE(v_cur, p_sql, DBMS_SQL.NATIVE);
    v_rows := DBMS_SQL.EXECUTE(v_cur);
    LOOP
      EXIT WHEN DBMS_SQL.FETCH_ROWS(v_cur) = 0;
    END LOOP;
    DBMS_SQL.CLOSE_CURSOR(v_cur);
  END ejecutar;
BEGIN
  FOR i IN 1..3 LOOP ejecutar; END LOOP;
  v_ini := SYSTIMESTAMP;
  FOR i IN 1..p_rep LOOP ejecutar; END LOOP;
  v_dur := SYSTIMESTAMP - v_ini;
  RETURN ROUND((EXTRACT(HOUR FROM v_dur) * 3600 + EXTRACT(MINUTE FROM v_dur) * 60
                + EXTRACT(SECOND FROM v_dur)) * 1000 / p_rep, 3);
END fn_medir_consulta;
/

-- Mide sin indice, crea el indice, vuelve a medir y guarda el resultado
CREATE OR REPLACE PROCEDURE sp_demo_indice (
    p_indice IN VARCHAR2, p_autor IN VARCHAR2, p_tabla IN VARCHAR2,
    p_ddl    IN VARCHAR2, p_sql   IN VARCHAR2)
IS
  v_antes NUMBER; v_despues NUMBER; v_mejora NUMBER;
BEGIN
  BEGIN
    EXECUTE IMMEDIATE 'DROP INDEX ' || p_indice;
  EXCEPTION WHEN OTHERS THEN NULL;
  END;
  DBMS_STATS.GATHER_TABLE_STATS(USER, p_tabla, cascade => TRUE);
  v_antes := fn_medir_consulta(p_sql);
  EXECUTE IMMEDIATE p_ddl;
  DBMS_STATS.GATHER_TABLE_STATS(USER, p_tabla, cascade => TRUE);
  v_despues := fn_medir_consulta(p_sql);
  v_mejora  := ROUND(100 * (v_antes - v_despues) / NULLIF(v_antes, 0), 2);
  DELETE FROM demo_indice_resultado WHERE indice = p_indice;
  INSERT INTO demo_indice_resultado (indice, autor, ms_antes, ms_despues, mejora_pct)
  VALUES (p_indice, p_autor, v_antes, v_despues, v_mejora);
  COMMIT;
  DBMS_OUTPUT.PUT_LINE(p_indice || ' | Tiempo ANTES: ' || TO_CHAR(v_antes, 'FM999990.000')
                       || ' ms | DESPUES: ' || TO_CHAR(v_despues, 'FM999990.000')
                       || ' ms | Mejora: ' || TO_CHAR(v_mejora, 'FM990.00') || ' %');
END sp_demo_indice;
/
SHOW ERRORS

COLUMN plan_table_output FORMAT A150

PROMPT ---------- Indice 1 (Integrante 1): IDX_LIQ_ORG_ESTADO
DROP INDEX idx_liq_org_estado;
EXEC DBMS_STATS.GATHER_TABLE_STATS(USER, 'LIQUIDACION_ORGANIZADOR')
PROMPT --- ANTES (sin indice)
SET AUTOTRACE ON
SET TIMING ON
SELECT COUNT(*), SUM(monto_neto) FROM liquidacion_organizador
 WHERE id_organizador = 2 AND estado = 'GENERADA';
SET AUTOTRACE OFF
CREATE INDEX idx_liq_org_estado ON liquidacion_organizador (id_organizador, estado);
EXEC DBMS_STATS.GATHER_TABLE_STATS(USER, 'LIQUIDACION_ORGANIZADOR', cascade => TRUE)
PROMPT --- DESPUES (con indice)
SET AUTOTRACE ON
SELECT COUNT(*), SUM(monto_neto) FROM liquidacion_organizador
 WHERE id_organizador = 2 AND estado = 'GENERADA';
SET AUTOTRACE OFF
SET TIMING OFF
EXEC sp_demo_indice('IDX_LIQ_ORG_ESTADO', 'ROMANI PARIONA, JIM MENLY', 'LIQUIDACION_ORGANIZADOR', q'[CREATE INDEX idx_liq_org_estado ON liquidacion_organizador (id_organizador, estado)]', q'[SELECT COUNT(*), SUM(monto_neto) FROM liquidacion_organizador WHERE id_organizador = 2 AND estado = 'GENERADA']')

PROMPT ---------- Indice 2 (Integrante 2): IDX_ORGFIN_RAZON_UPPER
DROP INDEX idx_orgfin_razon_upper;
EXEC DBMS_STATS.GATHER_TABLE_STATS(USER, 'ORGANIZADOR_FIN')
PROMPT --- ANTES (sin indice)
SET AUTOTRACE ON
SET TIMING ON
SELECT id_organizador, ruc, razon_social FROM organizador_fin
 WHERE UPPER(razon_social) = 'PRODUCTORA 77777 S.A.C.';
SET AUTOTRACE OFF
CREATE INDEX idx_orgfin_razon_upper ON organizador_fin (UPPER(razon_social));
EXEC DBMS_STATS.GATHER_TABLE_STATS(USER, 'ORGANIZADOR_FIN', cascade => TRUE)
PROMPT --- DESPUES (con indice)
SET AUTOTRACE ON
SELECT id_organizador, ruc, razon_social FROM organizador_fin
 WHERE UPPER(razon_social) = 'PRODUCTORA 77777 S.A.C.';
SET AUTOTRACE OFF
SET TIMING OFF
EXEC sp_demo_indice('IDX_ORGFIN_RAZON_UPPER', 'GUTIERREZ MENDOZA, ANGIE CELESTE', 'ORGANIZADOR_FIN', q'[CREATE INDEX idx_orgfin_razon_upper ON organizador_fin (UPPER(razon_social))]', q'[SELECT id_organizador, ruc, razon_social FROM organizador_fin WHERE UPPER(razon_social) = 'PRODUCTORA 77777 S.A.C.']')

PROMPT ---------- Indice 3 (Integrante 3): IDX_COMP_ORG_FECHA (LOCAL)
DROP INDEX idx_comp_org_fecha;
EXEC DBMS_STATS.GATHER_TABLE_STATS(USER, 'COMPROBANTE_ELECTRONICO')
PROMPT --- ANTES (sin indice)
SET AUTOTRACE ON
SET TIMING ON
SELECT COUNT(*), SUM(total) FROM comprobante_electronico
 WHERE id_organizador = 5001
   AND fecha_emision >= DATE '2026-10-01' AND fecha_emision < DATE '2026-11-01';
SET AUTOTRACE OFF
CREATE INDEX idx_comp_org_fecha ON comprobante_electronico (id_organizador, fecha_emision) LOCAL;
EXEC DBMS_STATS.GATHER_TABLE_STATS(USER, 'COMPROBANTE_ELECTRONICO', cascade => TRUE)
PROMPT --- DESPUES (con indice)
SET AUTOTRACE ON
SELECT COUNT(*), SUM(total) FROM comprobante_electronico
 WHERE id_organizador = 5001
   AND fecha_emision >= DATE '2026-10-01' AND fecha_emision < DATE '2026-11-01';
SET AUTOTRACE OFF
SET TIMING OFF
EXEC sp_demo_indice('IDX_COMP_ORG_FECHA', 'PAICO LAZARO, SAMUEL JESUS', 'COMPROBANTE_ELECTRONICO', q'[CREATE INDEX idx_comp_org_fecha ON comprobante_electronico (id_organizador, fecha_emision) LOCAL]', q'[SELECT COUNT(*), SUM(total) FROM comprobante_electronico WHERE id_organizador = 5001 AND fecha_emision >= DATE '2026-10-01' AND fecha_emision < DATE '2026-11-01']')

PROMPT ---------- Indice 4 (Integrante 4): IDX_VENTAS_EVENTO_LIQ (GLOBAL)
DROP INDEX idx_ventas_evento_liq;
EXEC DBMS_STATS.GATHER_TABLE_STATS(USER, 'VENTAS_CONCILIADAS')
PROMPT --- ANTES (sin indice)
SET AUTOTRACE ON
SET TIMING ON
SELECT COUNT(*), SUM(monto_bruto) FROM ventas_conciliadas
 WHERE id_evento = 2500 AND id_liquidacion IS NULL;
SET AUTOTRACE OFF
CREATE INDEX idx_ventas_evento_liq ON ventas_conciliadas (id_evento, id_liquidacion);
EXEC DBMS_STATS.GATHER_TABLE_STATS(USER, 'VENTAS_CONCILIADAS', cascade => TRUE)
PROMPT --- DESPUES (con indice)
SET AUTOTRACE ON
SELECT COUNT(*), SUM(monto_bruto) FROM ventas_conciliadas
 WHERE id_evento = 2500 AND id_liquidacion IS NULL;
SET AUTOTRACE OFF
SET TIMING OFF
EXEC sp_demo_indice('IDX_VENTAS_EVENTO_LIQ', 'CURI MAYTA, CARSON JOSE', 'VENTAS_CONCILIADAS', q'[CREATE INDEX idx_ventas_evento_liq ON ventas_conciliadas (id_evento, id_liquidacion)]', q'[SELECT COUNT(*), SUM(monto_bruto) FROM ventas_conciliadas WHERE id_evento = 2500 AND id_liquidacion IS NULL]')

PROMPT ################ RESUMEN DE INDICES (copiar al informe) ################
COLUMN indice FORMAT A25
COLUMN autor  FORMAT A35
SELECT indice, autor, ms_antes AS "ANTES_MS", ms_despues AS "DESPUES_MS", mejora_pct AS "MEJORA_PCT"
  FROM demo_indice_resultado ORDER BY medido_en, indice;
