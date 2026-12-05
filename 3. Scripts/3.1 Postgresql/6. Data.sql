-- =====================================================================
-- EventoPe | PostgreSQL 16 | 6. Data.sql
-- IMPORTANTE: TODOS LOS DATOS PERSONALES SON FICTICIOS.
--   * DNI en el rango 9000xxxx (no asignado a personas reales).
--   * Correos con el dominio reservado .test (RFC 2606), telefonos 900xxxxxx.
--   * RUC de organizadores 2099900xxxx (ficticios).
-- PARTE A: datos de negocio. 4 integrantes x 100 = 400 registros en las
--          tablas principales (usuario, transaccion_compra,
--          entrada_digital/ticket_qr_dinamico y control_acceso_puerta).
-- PARTE B: volumen adicional SOLO para medir indices (8. Pruebas.sql).
-- Requiere haber ejecutado 2. Tablas.sql y 4. Procedure_Functions.sql
-- =====================================================================
\set ON_ERROR_STOP on
SET search_path TO eventope, public;

-- =========================== PARTE A ================================
-- Catalogo de regiones (25 departamentos)
INSERT INTO region (id_region, nombre, macro_region) VALUES
 (1,'Lima','LIMA'),(2,'Callao','LIMA'),
 (3,'Tumbes','NORTE'),(4,'Piura','NORTE'),(5,'Lambayeque','NORTE'),(6,'La Libertad','NORTE'),
 (7,'Cajamarca','NORTE'),(8,'Amazonas','NORTE'),(9,'Ancash','NORTE'),
 (10,'Arequipa','SUR'),(11,'Moquegua','SUR'),(12,'Tacna','SUR'),(13,'Cusco','SUR'),
 (14,'Puno','SUR'),(15,'Apurimac','SUR'),(16,'Ica','SUR'),(17,'Madre de Dios','SUR'),
 (18,'Junin','CENTRO_ORIENTE'),(19,'Huanuco','CENTRO_ORIENTE'),(20,'Pasco','CENTRO_ORIENTE'),
 (21,'Huancavelica','CENTRO_ORIENTE'),(22,'Ayacucho','CENTRO_ORIENTE'),(23,'Ucayali','CENTRO_ORIENTE'),
 (24,'Loreto','CENTRO_ORIENTE'),(25,'San Martin','CENTRO_ORIENTE');

-- 12 organizadores ficticios
INSERT INTO organizador_evento (ruc, razon_social, nombre_comercial, email_contacto, telefono, cuenta_cci)
SELECT '2099900' || lpad(g::text, 4, '0'),
       (ARRAY['Andes','Pacifico','Inca','Selva','Costa','Sierra','Norte','Sur','Centro','Altiplano','Amazonia','Lomas'])[g]
         || ' Producciones S.A.C.',
       (ARRAY['Andes','Pacifico','Inca','Selva','Costa','Sierra','Norte','Sur','Centro','Altiplano','Amazonia','Lomas'])[g]
         || ' Producciones',
       'contacto' || g || '@organizador.eventope.test',
       '900' || lpad((100000 + g)::text, 6, '0'),
       '0029990000' || lpad(g::text, 10, '0')
FROM generate_series(1, 12) g;

-- 12 recintos (3 por macro-region)
INSERT INTO recinto (nombre, direccion, id_region, aforo_maximo, latitud, longitud) VALUES
 ('Arena Costa Verde',        'Circuito de Playas s/n, Lima',      1, 12000, -12.130000, -77.030000),
 ('Teatro Central de Lima',   'Jr. de la Union 500, Lima',         1,  1200, -12.046000, -77.030000),
 ('Explanada del Callao',     'Av. Costanera 1200, Callao',        2,  8000, -12.065000, -77.150000),
 ('Coliseo La Libertad',      'Av. Espana 1500, Trujillo',         6,  5000,  -8.109000, -79.021000),
 ('Anfiteatro de Piura',      'Av. Grau 900, Piura',               4,  3500,  -5.194000, -80.632000),
 ('Centro Cultural Chiclayo', 'Calle San Jose 300, Chiclayo',      5,   900,  -6.771000, -79.840000),
 ('Teatro Municipal Cusco',   'Plaza Regocijo 100, Cusco',        13,   900, -13.517000, -71.978000),
 ('Estadio Arequipa Norte',   'Av. Ejercito 2000, Arequipa',      10, 15000, -16.398000, -71.535000),
 ('Explanada Ica',            'Av. Cutervo 400, Ica',             16,  4000, -14.068000, -75.728000),
 ('Anfiteatro Amazonas',      'Malecon Tarapaca s/n, Iquitos',    24,  3000,  -3.745000, -73.247000),
 ('Coliseo Huancayo',         'Jr. Puno 700, Huancayo',           18,  6000, -12.065000, -75.204000),
 ('Plaza Mayor Ayacucho',     'Portal Union 10, Ayacucho',        22,  2500, -13.160000, -74.225000);

-- 40 eventos publicados (fechas futuras)
INSERT INTO evento_cultural (id_organizador, id_recinto, nombre, categoria, descripcion,
                             fecha_inicio, fecha_fin, estado, comision_pct, comision_asume)
SELECT 1 + (g - 1) % 12,
       1 + (g - 1) % 12,
       (ARRAY['Festival Rock','Noche de Teatro','Gran Concierto','Feria Cultural','Festival Andino',
              'Stand Up Comedy','Orquesta Sinfonica','Festival Electronico'])[1 + (g - 1) % 8] || ' ' || g,
       (ARRAY['CONCIERTO','TEATRO','CONCIERTO','CULTURAL','FESTIVAL','OTRO','CULTURAL','FESTIVAL'])[1 + (g - 1) % 8],
       'Evento de prueba numero ' || g || ' (datos ficticios)',
       timestamptz '2026-12-15 20:00-05' + (g - 1) * interval '3 days',
       timestamptz '2026-12-15 23:30-05' + (g - 1) * interval '3 days',
       'PUBLICADO',
       3 + (g % 3),
       CASE WHEN g % 2 = 0 THEN 'O' ELSE 'C' END
FROM generate_series(1, 40) g;

-- 3 zonas por evento (120 zonas)
INSERT INTO zona_entrada (id_evento, nombre, precio, stock_total, stock_disponible)
SELECT e.id_evento, z.nombre, z.precio + (e.id_evento % 5) * 10, z.stock, z.stock
  FROM evento_cultural e
 CROSS JOIN (VALUES ('VIP', 250.00, 300), ('PREFERENCIAL', 150.00, 800), ('GENERAL', 70.00, 2000))
       AS z(nombre, precio, stock);

-- 400 usuarios FICTICIOS (100 por integrante)
INSERT INTO usuario (nombres, apellidos, tipo_doc, nro_doc, email, telefono, fecha_nacimiento, nse, id_region)
SELECT (ARRAY['Lucia','Diego','Camila','Jorge','Valeria','Mateo','Sofia','Andres','Daniela','Luis',
              'Fernanda','Carlos','Mariana','Jose','Gabriela','Renzo','Alejandra','Miguel','Paola','Kevin'])[1 + g % 20],
       (ARRAY['Ramos','Torres','Huaman','Salazar','Paredes','Quispe','Flores','Rojas','Vargas','Castillo',
              'Mendoza','Chavez','Rios','Vega','Diaz','Cruz','Soto','Leon','Campos','Navarro'])[1 + (g * 7) % 20]
         || ' ' ||
       (ARRAY['Ramos','Torres','Huaman','Salazar','Paredes','Quispe','Flores','Rojas','Vargas','Castillo',
              'Mendoza','Chavez','Rios','Vega','Diaz','Cruz','Soto','Leon','Campos','Navarro'])[1 + (g * 13) % 20],
       'DNI',
       '9' || lpad(g::text, 7, '0'),                         -- 90000001 .. 90000400 (ficticio)
       'asistente' || g || '@correo.eventope.test',
       '900' || lpad(g::text, 6, '0'),
       date '1986-01-01' + (g * 23) % 8000,
       (ARRAY['A','B','C','D','E'])[1 + g % 5],
       1 + g % 25
FROM generate_series(1, 400) g;

-- 400 compras usando el procedimiento (genera transacciones, entradas y QR coherentes)
DO $$
DECLARE
  v_users BIGINT[];
  v_zonas INT[];
  v_id    BIGINT;
  i       INT;
BEGIN
  SELECT array_agg(id_usuario ORDER BY id_usuario) INTO v_users FROM usuario;
  SELECT array_agg(id_zona    ORDER BY id_zona)    INTO v_zonas FROM zona_entrada;
  FOR i IN 1..400 LOOP
    v_id := NULL;
    CALL sp_registrar_compra(
           v_users[1 + (i * 37) % array_length(v_users, 1)],
           v_zonas[1 + (i * 11) % array_length(v_zonas, 1)],
           1 + i % 4,
           (ARRAY['TARJETA','YAPE','PLIN','PAGOEFECTIVO'])[1 + i % 4],
           v_id);
  END LOOP;
END $$;

-- Distribuye las fechas de compra en los ultimos 30 dias
UPDATE transaccion_compra
   SET fecha_compra = now() - (id_transaccion % 30) * interval '1 day'
                            - ((id_transaccion * 37) % 1440) * interval '1 minute';

-- 400 lecturas en puerta usando el procedimiento:
--   300 VALIDO, 60 DUPLICADO (reingreso) y 40 QR_VENCIDO (captura de pantalla)
DO $$
DECLARE
  r     RECORD;
  v_res VARCHAR;
  n     INT := 0;
BEGIN
  FOR r IN SELECT ed.id_entrada, z.id_evento
             FROM entrada_digital ed JOIN zona_entrada z ON z.id_zona = ed.id_zona
            ORDER BY ed.codigo_serie
            LIMIT 340
  LOOP
    n := n + 1;
    v_res := NULL;
    IF n <= 300 THEN
      CALL sp_registrar_acceso(r.id_entrada, r.id_evento, 'P-' || (1 + n % 3), 'TAB-' || lpad((n % 20)::text, 3, '0'), true, v_res);
      IF n <= 60 THEN   -- segundo intento con la misma entrada -> DUPLICADO
        v_res := NULL;
        CALL sp_registrar_acceso(r.id_entrada, r.id_evento, 'P-' || (1 + (n + 1) % 3), 'TAB-' || lpad(((n + 5) % 20)::text, 3, '0'), true, v_res);
      END IF;
    ELSE                -- QR fuera de la ventana de rotacion -> QR_VENCIDO
      CALL sp_registrar_acceso(r.id_entrada, r.id_evento, 'P-' || (1 + n % 3), 'TAB-' || lpad((n % 20)::text, 3, '0'), false, v_res);
    END IF;
  END LOOP;
END $$;

-- Las lecturas ocurren entre 90 min antes y 30 min despues del inicio del evento
UPDATE control_acceso_puerta a
   SET fecha_hora = e.fecha_inicio - interval '90 minutes' + (a.id_acceso % 120) * interval '1 minute'
  FROM evento_cultural e
 WHERE e.id_evento = a.id_evento;

-- Conteo PARTE A
SELECT 'usuario' AS tabla, count(*) AS filas FROM usuario
UNION ALL SELECT 'evento_cultural', count(*) FROM evento_cultural
UNION ALL SELECT 'zona_entrada', count(*) FROM zona_entrada
UNION ALL SELECT 'transaccion_compra', count(*) FROM transaccion_compra
UNION ALL SELECT 'entrada_digital', count(*) FROM entrada_digital
UNION ALL SELECT 'ticket_qr_dinamico', count(*) FROM ticket_qr_dinamico
UNION ALL SELECT 'control_acceso_puerta', count(*) FROM control_acceso_puerta;

-- =========================== PARTE B ================================
-- Volumen SOLO para la demostracion de indices (datos sinteticos ficticios)
-- 100 000 usuarios adicionales
INSERT INTO usuario (nombres, apellidos, tipo_doc, nro_doc, email, fecha_nacimiento, nse, id_region)
SELECT 'Nombre' || g, 'Apellido' || g, 'DNI', lpad(g::text, 8, '0'),
       'user' || g || '@carga.eventope.test',
       date '1986-01-01' + (g % 8000), (ARRAY['A','B','C','D'])[1 + g % 4], 1 + g % 25
FROM generate_series(1, 100000) g;

-- 50 000 eventos historicos (5 % PUBLICADOS, el resto FINALIZADOS)
INSERT INTO evento_cultural (id_organizador, id_recinto, nombre, categoria, fecha_inicio, fecha_fin, estado, comision_pct)
SELECT 1 + g % 12, 1 + g % 12, 'Evento historico ' || g,
       (ARRAY['CONCIERTO','TEATRO','FESTIVAL','CULTURAL'])[1 + g % 4],
       timestamptz '2025-01-01 20:00-05' + (g % 700) * interval '1 day',
       timestamptz '2025-01-01 23:00-05' + (g % 700) * interval '1 day',
       CASE WHEN g % 20 = 0 THEN 'PUBLICADO' ELSE 'FINALIZADO' END,
       3 + g % 3
FROM generate_series(1, 50000) g;

-- 500 000 transacciones repartidas por macro-region (segun el recinto del evento)
CREATE TEMP TABLE tmp_evt AS
SELECT row_number() OVER (ORDER BY e.id_evento) - 1 AS n, e.id_evento, r.macro_region, e.comision_pct
  FROM evento_cultural e
  JOIN recinto rc ON rc.id_recinto = e.id_recinto
  JOIN region  r  ON r.id_region  = rc.id_region;

CREATE TEMP TABLE tmp_usr AS
SELECT row_number() OVER (ORDER BY id_usuario) - 1 AS n, id_usuario FROM usuario;

INSERT INTO transaccion_compra
  (macro_region, id_usuario, id_evento, fecha_compra, cantidad, subtotal, comision, total, medio_pago, estado)
SELECT t.macro_region, u.id_usuario, t.id_evento,
       now() - (g % 365) * interval '1 day' - (g % 1440) * interval '1 minute',
       x.q, x.q * x.precio,
       round(x.q * x.precio * t.comision_pct / 100, 2),
       x.q * x.precio + round(x.q * x.precio * t.comision_pct / 100, 2),
       (ARRAY['TARJETA','YAPE','PLIN','PAGOEFECTIVO'])[1 + g % 4], 'PAGADA'
FROM generate_series(1::bigint, 500000::bigint) g   -- BIGINT: g * 7919 supera el rango de INTEGER
CROSS JOIN (SELECT count(*) AS c FROM tmp_evt) te
CROSS JOIN (SELECT count(*) AS c FROM tmp_usr) tu
JOIN tmp_evt t ON t.n = (g * 31) % te.c
JOIN tmp_usr u ON u.n = (g * 7919) % tu.c
CROSS JOIN LATERAL (SELECT 1 + g % 4 AS q, (60 + (g % 20) * 10)::numeric AS precio) x;

-- 500 000 lecturas de QR en puerta del evento 1 (aprox. 70 % validas, 30 % rechazadas)
INSERT INTO control_acceso_puerta (id_entrada, id_evento, id_puerta, id_dispositivo, fecha_hora, resultado)
SELECT md5(((g * 13) % 80000)::text)::uuid, 1 + g % 4, 'P-' || (1 + g % 3), 'TAB-' || lpad((g % 20)::text, 3, '0'),
       timestamptz '2026-12-15 18:00-05' + (g % 28800) * interval '1 second',
       CASE g % 10 WHEN 7 THEN 'DUPLICADO' WHEN 8 THEN 'QR_VENCIDO' WHEN 9 THEN 'QR_VENCIDO' ELSE 'VALIDO' END
FROM generate_series(1, 500000) g;

ANALYZE;

-- Conteo final
SELECT 'usuario' AS tabla, count(*) AS filas FROM usuario
UNION ALL SELECT 'evento_cultural', count(*) FROM evento_cultural
UNION ALL SELECT 'transaccion_compra', count(*) FROM transaccion_compra
UNION ALL SELECT 'control_acceso_puerta', count(*) FROM control_acceso_puerta;
