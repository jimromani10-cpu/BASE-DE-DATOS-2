-- =====================================================================
-- EventoPe | PostgreSQL 16 | 4. Procedure_Functions.sql
-- Un procedimiento o funcion por integrante.
-- Los procedimientos de escritura son SECURITY DEFINER: los usuarios de
-- aplicacion solo reciben EXECUTE (principio de privilegios minimos).
-- =====================================================================
\set ON_ERROR_STOP on
SET search_path TO eventope, public;

-- ---------------------------------------------------------------------
-- Integrante 1: ROMANI PARIONA, JIM MENLY
-- sp_registrar_compra: compra sin sobreventa + emision de entradas y QR
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_registrar_compra(
    IN    p_id_usuario     BIGINT,
    IN    p_id_zona        INT,
    IN    p_cantidad       INT,
    IN    p_medio_pago     VARCHAR,
    INOUT p_id_transaccion BIGINT DEFAULT NULL)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = eventope, public
AS $$
DECLARE
  v_id_evento INT;            v_precio   NUMERIC(10,2);
  v_estado    VARCHAR(12);    v_macro    VARCHAR(15);
  v_pct       NUMERIC(4,2);   v_asume    CHAR(1);
  v_subtotal  NUMERIC(12,2);  v_comision NUMERIC(12,2);  v_total NUMERIC(12,2);
  v_id_entrada UUID;          i INT;
BEGIN
  IF p_cantidad NOT BETWEEN 1 AND 8 THEN
    RAISE EXCEPTION 'Cantidad invalida: % (permitido 1 a 8)', p_cantidad;
  END IF;

  -- 1) Descuento ATOMICO de stock: evita la sobreventa en los picos de demanda
  UPDATE zona_entrada
     SET stock_disponible = stock_disponible - p_cantidad
   WHERE id_zona = p_id_zona AND stock_disponible >= p_cantidad
  RETURNING id_evento, precio INTO v_id_evento, v_precio;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Stock insuficiente o zona inexistente (zona=%)', p_id_zona;
  END IF;

  -- 2) Datos del evento y macro-region (clave de fragmentacion)
  SELECT e.estado, e.comision_pct, e.comision_asume, r.macro_region
    INTO v_estado, v_pct, v_asume, v_macro
    FROM evento_cultural e
    JOIN recinto rc ON rc.id_recinto = e.id_recinto
    JOIN region  r  ON r.id_region  = rc.id_region
   WHERE e.id_evento = v_id_evento;
  IF v_estado <> 'PUBLICADO' THEN
    RAISE EXCEPTION 'El evento % no esta disponible para la venta (estado=%)', v_id_evento, v_estado;
  END IF;

  -- 3) Importes: comision 3%-5%, asumida por el comprador (C) o el organizador (O)
  v_subtotal := v_precio * p_cantidad;
  v_comision := round(v_subtotal * v_pct / 100, 2);
  v_total    := v_subtotal + CASE WHEN v_asume = 'C' THEN v_comision ELSE 0 END;

  p_id_transaccion := nextval('eventope.seq_transaccion');
  INSERT INTO transaccion_compra
    (id_transaccion, macro_region, id_usuario, id_evento, cantidad, subtotal, comision, total, medio_pago, estado)
  VALUES
    (p_id_transaccion, v_macro, p_id_usuario, v_id_evento, p_cantidad, v_subtotal, v_comision, v_total,
     p_medio_pago, 'PAGADA');   -- se asume pago aprobado por la pasarela

  -- 4) Emision de entradas digitales con su semilla de QR dinamico
  FOR i IN 1..p_cantidad LOOP
    INSERT INTO entrada_digital (id_transaccion, macro_region, id_zona, codigo_serie)
    VALUES (p_id_transaccion, v_macro, p_id_zona,
            'EP-' || to_char(v_id_evento,'FM000000') || '-' || upper(encode(gen_random_bytes(4),'hex')))
    RETURNING id_entrada INTO v_id_entrada;

    INSERT INTO ticket_qr_dinamico (id_entrada, secreto)
    VALUES (v_id_entrada, gen_random_bytes(32));
  END LOOP;
END;
$$;
COMMENT ON PROCEDURE sp_registrar_compra(BIGINT, INT, INT, VARCHAR, BIGINT)
  IS 'Integrante 1 - Registra una compra sin sobreventa y emite entradas con QR dinamico';

-- ---------------------------------------------------------------------
-- Integrante 2: GUTIERREZ MENDOZA, ANGIE CELESTE
-- fn_resumen_ventas_evento: ocupacion, recaudacion y comision por zona
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_resumen_ventas_evento(p_id_evento INT)
RETURNS TABLE (zona VARCHAR, stock_total INT, vendidas INT, disponibles INT,
               ocupacion_pct NUMERIC, recaudado NUMERIC, comision_estimada NUMERIC)
LANGUAGE sql STABLE
SET search_path = eventope, public
AS $$
  SELECT z.nombre,
         z.stock_total,
         (z.stock_total - z.stock_disponible),
         z.stock_disponible,
         round(100.0 * (z.stock_total - z.stock_disponible) / z.stock_total, 1),
         (z.stock_total - z.stock_disponible) * z.precio,
         round((z.stock_total - z.stock_disponible) * z.precio * e.comision_pct / 100, 2)
    FROM zona_entrada z
    JOIN evento_cultural e ON e.id_evento = z.id_evento
   WHERE z.id_evento = p_id_evento
   ORDER BY z.precio DESC;
$$;
COMMENT ON FUNCTION fn_resumen_ventas_evento(INT)
  IS 'Integrante 2 - Resumen de ventas, ocupacion y comision por zona de un evento';

-- ---------------------------------------------------------------------
-- Integrante 3: PAICO LAZARO, SAMUEL JESUS
-- sp_registrar_acceso: valida la entrada en puerta y deja bitacora
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_registrar_acceso(
    IN    p_id_entrada     UUID,
    IN    p_id_evento      INT,
    IN    p_id_puerta      VARCHAR,
    IN    p_id_dispositivo VARCHAR,
    IN    p_qr_vigente     BOOLEAN,      -- resultado de validar el codigo rotativo (HMAC) en la app
    INOUT p_resultado      VARCHAR DEFAULT NULL)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = eventope, public
AS $$
DECLARE
  v_estado VARCHAR(10);
BEGIN
  -- Bloquea la entrada: dos puertas no pueden validar la misma entrada a la vez
  SELECT ed.estado INTO v_estado
    FROM entrada_digital ed
    JOIN zona_entrada z ON z.id_zona = ed.id_zona
   WHERE ed.id_entrada = p_id_entrada AND z.id_evento = p_id_evento
   FOR UPDATE OF ed;

  IF NOT FOUND THEN
    p_resultado := 'NO_EXISTE';
  ELSIF v_estado = 'ANULADA' THEN
    p_resultado := 'ANULADA';
  ELSIF v_estado = 'USADA' THEN
    p_resultado := 'DUPLICADO';          -- intento de reutilizar una entrada ya ingresada
  ELSIF NOT p_qr_vigente THEN
    p_resultado := 'QR_VENCIDO';         -- captura de pantalla / codigo fuera de ventana
  ELSE
    UPDATE entrada_digital SET estado = 'USADA' WHERE id_entrada = p_id_entrada;
    p_resultado := 'VALIDO';
  END IF;

  INSERT INTO control_acceso_puerta (id_entrada, id_evento, id_puerta, id_dispositivo, resultado)
  VALUES (p_id_entrada, p_id_evento, p_id_puerta, p_id_dispositivo, p_resultado);
END;
$$;
COMMENT ON PROCEDURE sp_registrar_acceso(UUID, INT, VARCHAR, VARCHAR, BOOLEAN, VARCHAR)
  IS 'Integrante 3 - Valida un QR en puerta (VALIDO/DUPLICADO/QR_VENCIDO/ANULADA/NO_EXISTE)';

-- ---------------------------------------------------------------------
-- Integrante 4: CURI MAYTA, CARSON JOSE
-- sp_anular_compra: anula una compra no usada y devuelve el stock
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_anular_compra(
    IN    p_id_transaccion    BIGINT,
    IN    p_motivo            VARCHAR,
    INOUT p_entradas_anuladas INT DEFAULT NULL)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = eventope, public
AS $$
DECLARE
  v_estado VARCHAR(10);
  v_macro  VARCHAR(15);
  v_usadas INT;
  r        RECORD;
BEGIN
  SELECT estado, macro_region INTO v_estado, v_macro
    FROM transaccion_compra
   WHERE id_transaccion = p_id_transaccion
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'La transaccion % no existe', p_id_transaccion;
  END IF;
  IF v_estado <> 'PAGADA' THEN
    RAISE EXCEPTION 'Solo se anulan compras PAGADAS (estado actual=%)', v_estado;
  END IF;

  SELECT count(*) INTO v_usadas
    FROM entrada_digital
   WHERE id_transaccion = p_id_transaccion AND macro_region = v_macro AND estado = 'USADA';
  IF v_usadas > 0 THEN
    RAISE EXCEPTION 'No se puede anular: % entrada(s) ya ingresaron al evento', v_usadas;
  END IF;

  -- Devuelve el stock a cada zona
  FOR r IN SELECT id_zona, count(*)::INT AS n
             FROM entrada_digital
            WHERE id_transaccion = p_id_transaccion AND macro_region = v_macro AND estado = 'VALIDA'
            GROUP BY id_zona
  LOOP
    UPDATE zona_entrada SET stock_disponible = stock_disponible + r.n WHERE id_zona = r.id_zona;
  END LOOP;

  UPDATE entrada_digital SET estado = 'ANULADA'
   WHERE id_transaccion = p_id_transaccion AND macro_region = v_macro AND estado = 'VALIDA';
  GET DIAGNOSTICS p_entradas_anuladas = ROW_COUNT;

  UPDATE transaccion_compra
     SET estado = 'ANULADA', motivo_anulacion = p_motivo
   WHERE id_transaccion = p_id_transaccion AND macro_region = v_macro;

  RAISE NOTICE 'Compra % (%) anulada: % entradas. Motivo: %',
               p_id_transaccion, v_macro, p_entradas_anuladas, p_motivo;
END;
$$;
COMMENT ON PROCEDURE sp_anular_compra(BIGINT, VARCHAR, INT)
  IS 'Integrante 4 - Anula una compra no utilizada y devuelve el stock';

-- Verificacion
SELECT p.proname AS objeto,
       CASE p.prokind WHEN 'p' THEN 'PROCEDURE' WHEN 'f' THEN 'FUNCTION' END AS tipo,
       pg_get_function_identity_arguments(p.oid) AS argumentos,
       p.prosecdef AS security_definer
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
 WHERE n.nspname = 'eventope'
 ORDER BY 1;
