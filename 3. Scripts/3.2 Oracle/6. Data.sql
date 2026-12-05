-- =====================================================================
-- EventoPe | Oracle 21c XE | 6. Data.sql   (conectar como EVENTOPE_FIN)
-- IMPORTANTE: TODOS LOS DATOS SON FICTICIOS (RUC 2099900xxxx / 200000xxxxx,
-- correos con dominio reservado .test, CCI de prueba).
-- PARTE A: datos de negocio (>= 400 registros en las tablas principales:
--          evento_fin, ventas_conciliadas, liquidacion_organizador,
--          comprobante_electronico, pago_liquidacion). Usa los 4 procedimientos.
-- PARTE B: volumen adicional SOLO para medir indices (8. Pruebas.sql).
-- Requiere 2. Tablas.sql y 4. Procedure_Functions.sql
-- =====================================================================
SET ECHO ON
SET SQLBLANKLINES ON
SET DEFINE OFF
SET SERVEROUTPUT ON
SET TIMING ON
WHENEVER SQLERROR CONTINUE

-- =========================== PARTE A ================================
INSERT INTO plan_comision VALUES (1, 'Inicial',      0,      50000, 5.00);
INSERT INTO plan_comision VALUES (2, 'Intermedio',   50000,  200000, 4.00);
INSERT INTO plan_comision VALUES (3, 'Alto volumen', 200000, NULL,  3.00);
COMMIT;

-- Organizadores (mismos ids que PostgreSQL), cuentas y eventos
DECLARE
  TYPE t_txt IS TABLE OF VARCHAR2(40);
  v_nom    t_txt := t_txt('Andes','Pacifico','Inca','Selva','Costa','Sierra',
                          'Norte','Sur','Centro','Altiplano','Amazonia','Lomas');
  v_banco  t_txt := t_txt('BCP','BBVA','INTERBANK','SCOTIABANK');
  v_region t_txt := t_txt('LIMA','NORTE','SUR','CENTRO_ORIENTE');
  v_evento t_txt := t_txt('Festival Rock','Noche de Teatro','Gran Concierto','Feria Cultural',
                          'Festival Andino','Stand Up Comedy','Orquesta Sinfonica','Festival Electronico');
BEGIN
  FOR i IN 1..12 LOOP
    INSERT INTO organizador_fin (id_organizador, ruc, razon_social, email_facturacion)
    VALUES (i, '2099900' || LPAD(i, 4, '0'), v_nom(i) || ' Producciones S.A.C.',
            'facturacion' || i || '@organizador.eventope.test');
    INSERT INTO cuenta_bancaria (id_organizador, banco, cci, moneda)
    VALUES (i, v_banco(MOD(i - 1, 4) + 1), '0029990000' || LPAD(i, 10, '0'), 'PEN');
  END LOOP;

  -- 40 eventos vigentes (ids 1..40, iguales a PostgreSQL): pendientes de liquidar
  FOR e IN 1..40 LOOP
    INSERT INTO evento_fin (id_evento, id_organizador, nombre, fecha_evento, macro_region)
    VALUES (e, MOD(e - 1, 12) + 1, v_evento(MOD(e - 1, 8) + 1) || ' ' || e,
            DATE '2026-12-15' + (e - 1) * 3, v_region(TRUNC(MOD(e - 1, 12) / 3) + 1));
  END LOOP;

  -- 400 eventos historicos de 2026 (ids 41..440)
  FOR e IN 41..440 LOOP
    INSERT INTO evento_fin (id_evento, id_organizador, nombre, fecha_evento, macro_region)
    VALUES (e, MOD(e - 1, 12) + 1, 'Evento historico ' || e,
            DATE '2026-01-05' + MOD(e * 7, 330), v_region(TRUNC(MOD(e - 1, 12) / 3) + 1));
  END LOOP;
  COMMIT;
END;
/

-- 400 ventas conciliadas de los eventos vigentes (simulan la carga del ETL)
INSERT INTO ventas_conciliadas (id_transaccion_pg, id_evento, id_organizador, macro_region, monto_bruto, fecha_pago)
SELECT g.lv, e.id_evento, e.id_organizador, e.macro_region,
       70 + MOD(g.lv * 37, 34) * 10,
       TIMESTAMP '2026-11-01 10:00:00' + NUMTODSINTERVAL(g.lv * 90, 'MINUTE')
  FROM (SELECT LEVEL AS lv FROM dual CONNECT BY LEVEL <= 400) g
  JOIN evento_fin e ON e.id_evento = MOD(g.lv - 1, 40) + 1;
COMMIT;

-- 100 devoluciones sobre esas ventas
INSERT INTO devolucion_venta (id_venta, monto, motivo, fecha_devolucion, estado)
SELECT id_venta, monto_bruto, 'Reembolso solicitado por el asistente (prueba ' || id_transaccion_pg || ')',
       DATE '2026-11-20',
       CASE MOD(id_transaccion_pg, 12) WHEN 0 THEN 'RECHAZADA' WHEN 4 THEN 'SOLICITADA' ELSE 'APROBADA' END
  FROM ventas_conciliadas
 WHERE id_transaccion_pg <= 400 AND MOD(id_transaccion_pg, 4) = 0;
COMMIT;

-- Ciclo completo de los 400 eventos historicos con los 4 procedimientos:
-- ventas -> liquidacion -> comprobante (crea particiones mensuales) -> pago
DECLARE
  v_liq   NUMBER;  v_comp NUMBER;  v_pago NUMBER;  v_cta NUMBER;
  v_org   NUMBER;  v_reg  VARCHAR2(15);  v_fecha DATE;
BEGIN
  FOR e IN 41..440 LOOP
    SELECT id_organizador, macro_region, fecha_evento INTO v_org, v_reg, v_fecha
      FROM evento_fin WHERE id_evento = e;
    FOR k IN 1..3 LOOP
      INSERT INTO ventas_conciliadas (id_transaccion_pg, id_evento, id_organizador, macro_region, monto_bruto, fecha_pago)
      VALUES (100000 + e * 10 + k, e, v_org, v_reg, 80 + MOD(e * k * 13, 30) * 15, CAST(v_fecha - 10 + k AS TIMESTAMP));
    END LOOP;
    sp_generar_liquidacion(v_org, e, v_liq, v_fecha + 2);
    sp_emitir_comprobante(v_liq, v_comp, v_fecha + 3);
    SELECT MIN(id_cuenta) INTO v_cta FROM cuenta_bancaria WHERE id_organizador = v_org AND estado = 'ACTIVA';
    sp_registrar_pago_liquidacion(v_liq, v_cta, 'OP' || LPAD(e, 10, '0'), v_pago, v_fecha + 5);
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('Ciclo historico completado para 400 eventos');
END;
/

-- Conteo PARTE A
SELECT 'organizador_fin' AS tabla, COUNT(*) AS filas FROM organizador_fin
UNION ALL SELECT 'cuenta_bancaria',         COUNT(*) FROM cuenta_bancaria
UNION ALL SELECT 'evento_fin',              COUNT(*) FROM evento_fin
UNION ALL SELECT 'ventas_conciliadas',      COUNT(*) FROM ventas_conciliadas
UNION ALL SELECT 'liquidacion_organizador', COUNT(*) FROM liquidacion_organizador
UNION ALL SELECT 'comprobante_electronico', COUNT(*) FROM comprobante_electronico
UNION ALL SELECT 'pago_liquidacion',        COUNT(*) FROM pago_liquidacion
UNION ALL SELECT 'devolucion_venta',        COUNT(*) FROM devolucion_venta;

-- =========================== PARTE B ================================
-- 100 000 organizadores adicionales (ids 1001..101000)
INSERT INTO organizador_fin (id_organizador, ruc, razon_social, email_facturacion)
SELECT 1000 + LEVEL, TO_CHAR(20000000000 + LEVEL), 'PRODUCTORA ' || LEVEL || ' S.A.C.',
       'fact' || LEVEL || '@carga.eventope.test'
  FROM dual CONNECT BY LEVEL <= 100000;
COMMIT;

-- 1 000 eventos de carga (ids 2001..3000)
INSERT INTO evento_fin (id_evento, id_organizador, nombre, fecha_evento, macro_region, estado_liquidacion)
SELECT 2000 + LEVEL, MOD(LEVEL, 12) + 1, 'Evento de carga ' || LEVEL, DATE '2026-01-01' + MOD(LEVEL, 330),
       CASE MOD(LEVEL, 4) WHEN 0 THEN 'LIMA' WHEN 1 THEN 'NORTE' WHEN 2 THEN 'SUR' ELSE 'CENTRO_ORIENTE' END,
       'PENDIENTE'
  FROM dual CONNECT BY LEVEL <= 1000;
COMMIT;

-- 300 000 ventas pendientes de esos eventos
INSERT INTO ventas_conciliadas (id_transaccion_pg, id_evento, id_organizador, macro_region, monto_bruto, fecha_pago)
SELECT 10000000 + LEVEL,
       2001 + MOD(LEVEL, 1000),
       MOD(1 + MOD(LEVEL, 1000), 12) + 1,
       CASE MOD(1 + MOD(LEVEL, 1000), 4) WHEN 0 THEN 'LIMA' WHEN 1 THEN 'NORTE' WHEN 2 THEN 'SUR' ELSE 'CENTRO_ORIENTE' END,
       90 + MOD(LEVEL, 10) * 45,
       TIMESTAMP '2026-01-01 10:00:00' + NUMTODSINTERVAL(MOD(LEVEL, 480000), 'MINUTE')
  FROM dual CONNECT BY LEVEL <= 300000;
COMMIT;

-- 200 000 liquidaciones historicas (2 % GENERADAS)
INSERT INTO liquidacion_organizador
  (id_organizador, id_evento, fecha_generacion, monto_bruto, comision, igv_comision, monto_neto, estado)
SELECT MOD(LEVEL, 12) + 1, 41 + MOD(LEVEL, 400), DATE '2026-01-01' + MOD(LEVEL, 300),
       1000 + MOD(LEVEL, 500), 50, 9, 941 + MOD(LEVEL, 500),
       CASE MOD(LEVEL, 50) WHEN 0 THEN 'GENERADA' ELSE 'PAGADA' END
  FROM dual CONNECT BY LEVEL <= 200000;
COMMIT;

-- 300 000 comprobantes en 2026 (Oracle crea automaticamente las particiones mensuales)
INSERT INTO comprobante_electronico
  (tipo_comprobante, serie, correlativo, fecha_emision, id_organizador, base_imponible, igv, total, estado_sunat)
SELECT '01', 'F999', LEVEL, DATE '2026-01-01' + MOD(LEVEL, 334), 1000 + MOD(LEVEL, 100000) + 1,
       100 + MOD(LEVEL, 900), ROUND((100 + MOD(LEVEL, 900)) * 0.18, 2),
       ROUND((100 + MOD(LEVEL, 900)) * 1.18, 2), 'ACEPTADO'
  FROM dual CONNECT BY LEVEL <= 300000;
COMMIT;

EXEC DBMS_STATS.GATHER_SCHEMA_STATS(USER);

-- Conteo final
SELECT 'organizador_fin' AS tabla, COUNT(*) AS filas FROM organizador_fin
UNION ALL SELECT 'evento_fin',              COUNT(*) FROM evento_fin
UNION ALL SELECT 'ventas_conciliadas',      COUNT(*) FROM ventas_conciliadas
UNION ALL SELECT 'liquidacion_organizador', COUNT(*) FROM liquidacion_organizador
UNION ALL SELECT 'comprobante_electronico', COUNT(*) FROM comprobante_electronico;
