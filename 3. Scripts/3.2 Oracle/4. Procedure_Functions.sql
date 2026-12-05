-- =====================================================================
-- EventoPe | Oracle 21c XE | 4. Procedure_Functions.sql  (conectar como EVENTOPE_FIN)
-- Un procedimiento o funcion por integrante. Todos son de derechos del
-- definidor: los usuarios finales solo reciben EXECUTE.
-- =====================================================================
SET ECHO ON
SET SQLBLANKLINES ON
SET DEFINE OFF

-- ---------------------------------------------------------------------
-- Integrante 1: ROMANI PARIONA, JIM MENLY
-- fn_calcular_comision: comision segun el tramo de volumen (3 % a 5 %)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_calcular_comision (p_monto_bruto IN NUMBER)
RETURN NUMBER
IS
  v_pct plan_comision.porcentaje%TYPE;
BEGIN
  IF p_monto_bruto IS NULL OR p_monto_bruto < 0 THEN
    RAISE_APPLICATION_ERROR(-20001, 'Monto bruto invalido');
  END IF;
  SELECT porcentaje INTO v_pct
    FROM plan_comision
   WHERE p_monto_bruto >= monto_desde
     AND (monto_hasta IS NULL OR p_monto_bruto < monto_hasta);
  RETURN ROUND(p_monto_bruto * v_pct / 100, 2);
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20002, 'No existe tramo de comision para el monto indicado');
END fn_calcular_comision;
/

-- ---------------------------------------------------------------------
-- Integrante 2: GUTIERREZ MENDOZA, ANGIE CELESTE
-- sp_generar_liquidacion: agrupa las ventas pendientes de un evento,
-- descuenta devoluciones aprobadas y calcula comision, IGV y neto.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_generar_liquidacion (
    p_id_organizador IN  NUMBER,
    p_id_evento      IN  NUMBER,
    p_id_liquidacion OUT NUMBER,
    p_fecha          IN  DATE DEFAULT SYSDATE)
IS
  v_existe   NUMBER;
  v_bruto    NUMBER(14,2);
  v_devuelto NUMBER(14,2);
  v_comision NUMBER(14,2);
  v_igv      NUMBER(14,2);
  v_neto     NUMBER(14,2);
BEGIN
  SELECT COUNT(*) INTO v_existe
    FROM evento_fin
   WHERE id_evento = p_id_evento AND id_organizador = p_id_organizador;
  IF v_existe = 0 THEN
    RAISE_APPLICATION_ERROR(-20011, 'El evento no pertenece al organizador indicado');
  END IF;

  -- 1) Cabecera provisional
  INSERT INTO liquidacion_organizador
         (id_organizador, id_evento, fecha_generacion, monto_bruto, comision, igv_comision, monto_neto)
  VALUES (p_id_organizador, p_id_evento, p_fecha, 0, 0, 0, 0)
  RETURNING id_liquidacion INTO p_id_liquidacion;

  -- 2) "Reclama" las ventas pendientes (bloquea las filas: evita liquidar dos veces)
  UPDATE ventas_conciliadas
     SET id_liquidacion = p_id_liquidacion
   WHERE id_organizador = p_id_organizador
     AND id_evento      = p_id_evento
     AND id_liquidacion IS NULL;
  IF SQL%ROWCOUNT = 0 THEN
    RAISE_APPLICATION_ERROR(-20010, 'No hay ventas pendientes de liquidar para el evento');
  END IF;

  -- 3) Bruto - devoluciones aprobadas; comision por tramo; IGV 18 % de la comision
  SELECT NVL(SUM(monto_bruto), 0) INTO v_bruto
    FROM ventas_conciliadas WHERE id_liquidacion = p_id_liquidacion;
  SELECT NVL(SUM(d.monto), 0) INTO v_devuelto
    FROM devolucion_venta d JOIN ventas_conciliadas v ON v.id_venta = d.id_venta
   WHERE v.id_liquidacion = p_id_liquidacion AND d.estado = 'APROBADA';

  v_bruto    := v_bruto - v_devuelto;
  v_comision := fn_calcular_comision(v_bruto);
  v_igv      := ROUND(v_comision * 0.18, 2);
  v_neto     := v_bruto - v_comision - v_igv;

  UPDATE liquidacion_organizador
     SET monto_bruto = v_bruto, comision = v_comision,
         igv_comision = v_igv,  monto_neto = v_neto
   WHERE id_liquidacion = p_id_liquidacion;

  UPDATE evento_fin SET estado_liquidacion = 'LIQUIDADO' WHERE id_evento = p_id_evento;
  COMMIT;
EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    RAISE;
END sp_generar_liquidacion;
/

-- ---------------------------------------------------------------------
-- Integrante 3: PAICO LAZARO, SAMUEL JESUS
-- sp_emitir_comprobante: factura electronica por la comision (serie F001)
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_emitir_comprobante (
    p_id_liquidacion IN  NUMBER,
    p_id_comprobante OUT NUMBER,
    p_fecha          IN  DATE DEFAULT SYSDATE)
IS
  v_liq    liquidacion_organizador%ROWTYPE;
  v_existe NUMBER;
  v_corr   NUMBER;
BEGIN
  SELECT * INTO v_liq
    FROM liquidacion_organizador
   WHERE id_liquidacion = p_id_liquidacion
     FOR UPDATE;

  IF v_liq.estado <> 'GENERADA' THEN
    RAISE_APPLICATION_ERROR(-20020, 'La liquidacion no esta en estado GENERADA');
  END IF;

  SELECT COUNT(*) INTO v_existe
    FROM comprobante_electronico WHERE id_liquidacion = p_id_liquidacion;
  IF v_existe > 0 THEN
    RAISE_APPLICATION_ERROR(-20021, 'La liquidacion ya tiene un comprobante emitido');
  END IF;

  v_corr := seq_corr_f001.NEXTVAL;

  INSERT INTO comprobante_electronico
         (tipo_comprobante, serie, correlativo, fecha_emision, id_organizador, id_liquidacion,
          base_imponible, igv, total, estado_sunat)
  VALUES ('01', 'F001', v_corr, p_fecha, v_liq.id_organizador, p_id_liquidacion,
          v_liq.comision, v_liq.igv_comision, v_liq.comision + v_liq.igv_comision, 'ACEPTADO')
  RETURNING id_comprobante INTO p_id_comprobante;

  UPDATE liquidacion_organizador SET estado = 'APROBADA' WHERE id_liquidacion = p_id_liquidacion;
  COMMIT;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    ROLLBACK;
    RAISE_APPLICATION_ERROR(-20022, 'Liquidacion inexistente');
  WHEN OTHERS THEN
    ROLLBACK;
    RAISE;
END sp_emitir_comprobante;
/

-- ---------------------------------------------------------------------
-- Integrante 4: CURI MAYTA, CARSON JOSE
-- sp_registrar_pago_liquidacion: abona el neto en la cuenta del organizador
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_registrar_pago_liquidacion (
    p_id_liquidacion IN  NUMBER,
    p_id_cuenta      IN  NUMBER,
    p_nro_operacion  IN  VARCHAR2,
    p_id_pago        OUT NUMBER,
    p_fecha          IN  DATE DEFAULT SYSDATE)
IS
  v_liq        liquidacion_organizador%ROWTYPE;
  v_org_cuenta cuenta_bancaria.id_organizador%TYPE;
  v_est_cuenta cuenta_bancaria.estado%TYPE;
BEGIN
  SELECT * INTO v_liq
    FROM liquidacion_organizador
   WHERE id_liquidacion = p_id_liquidacion
     FOR UPDATE;
  IF v_liq.estado <> 'APROBADA' THEN
    RAISE_APPLICATION_ERROR(-20030, 'Solo se pagan liquidaciones APROBADAS (estado=' || v_liq.estado || ')');
  END IF;

  SELECT id_organizador, estado INTO v_org_cuenta, v_est_cuenta
    FROM cuenta_bancaria WHERE id_cuenta = p_id_cuenta;
  IF v_org_cuenta <> v_liq.id_organizador OR v_est_cuenta <> 'ACTIVA' THEN
    RAISE_APPLICATION_ERROR(-20031, 'La cuenta no esta activa o no pertenece al organizador');
  END IF;

  INSERT INTO pago_liquidacion (id_liquidacion, id_cuenta, monto, fecha_pago, nro_operacion, estado)
  VALUES (p_id_liquidacion, p_id_cuenta, v_liq.monto_neto, p_fecha, p_nro_operacion, 'PROCESADO')
  RETURNING id_pago INTO p_id_pago;

  UPDATE liquidacion_organizador
     SET estado = 'PAGADA', fecha_pago = p_fecha
   WHERE id_liquidacion = p_id_liquidacion;
  COMMIT;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    ROLLBACK;
    RAISE_APPLICATION_ERROR(-20032, 'Liquidacion o cuenta inexistente');
  WHEN OTHERS THEN
    ROLLBACK;
    RAISE;
END sp_registrar_pago_liquidacion;
/

-- Verificacion: objetos validos
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('FUNCTION','PROCEDURE')
 ORDER BY object_name;
SHOW ERRORS
