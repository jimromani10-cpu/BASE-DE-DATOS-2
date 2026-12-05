-- =====================================================================
-- EventoPe | Cassandra 4.1 | 7. Consultas.cql
-- Consultas NoSQL (CQL) que responden preguntas del negocio, una por
-- integrante. Todas filtran por la CLAVE DE PARTICION (acceso a un solo
-- nodo/particion, sin ALLOW FILTERING) y usan las UDF/UDA del archivo 4.
-- Ejecutar: cqlsh cass1 -u cassandra -p cassandra -f "7. Consultas.cql"
-- =====================================================================
USE eventope_ks;
CONSISTENCY LOCAL_ONE;

-- ---------------------------------------------------------------------
-- Integrante 1: ROMANI PARIONA, JIM MENLY
-- Pregunta: "Que entradas tiene el asistente 25 y cuanto paga en total
--            incluida la comision de servicio (5 %)?"
-- ---------------------------------------------------------------------
SELECT fecha_compra, nombre_evento, zona, precio,
       fn_precio_con_comision(precio, 5) AS precio_con_comision, estado, codigo_serie
  FROM entradas_por_usuario
 WHERE id_usuario = 25;

-- Mismas entradas, solo las compradas en noviembre 2026 (rango sobre la clave de agrupamiento)
SELECT fecha_compra, nombre_evento, estado
  FROM entradas_por_usuario
 WHERE id_usuario = 25
   AND fecha_compra >= '2026-11-01 00:00:00-0500'
   AND fecha_compra <  '2026-12-01 00:00:00-0500';

-- Token vigente del QR dinamico y segundos que le quedan de vida (TTL)
SELECT id_entrada, token_qr, version_clave, TTL(token_qr) AS segundos_restantes
  FROM qr_token_activo
 WHERE id_entrada = 00000000-0000-4000-8000-000000000001;

-- ---------------------------------------------------------------------
-- Integrante 2: GUTIERREZ MENDOZA, ANGIE CELESTE
-- Pregunta: "Cual fue la latencia promedio de validacion del QR y el aforo
--            por puerta en el evento 1 (15/12/2026)?"
-- ---------------------------------------------------------------------
SELECT COUNT(*) AS lecturas,
       uda_latencia_promedio(latencia_ms) AS latencia_promedio_ms,
       MIN(latencia_ms) AS minima_ms, MAX(latencia_ms) AS maxima_ms
  FROM lecturas_qr_por_evento
 WHERE id_evento = 1 AND fecha = '2026-12-15';

SELECT id_puerta, ingresos, rechazos
  FROM aforo_por_puerta
 WHERE id_evento = 1;

-- ---------------------------------------------------------------------
-- Integrante 3: PAICO LAZARO, SAMUEL JESUS
-- Pregunta: "Que porcentaje de lecturas fue rechazado en el evento 2 y
--            cuales son las ultimas alertas de fraude del evento 3?"
-- ---------------------------------------------------------------------
SELECT COUNT(*) AS total_lecturas,
       SUM(fn_es_rechazo(resultado)) AS rechazadas
  FROM lecturas_qr_por_evento
 WHERE id_evento = 2 AND fecha = '2026-12-18';

SELECT fecha_hora, motivo, severidad, id_puerta, id_dispositivo, id_entrada
  FROM alertas_fraude_por_evento
 WHERE id_evento = 3
 LIMIT 10;

-- Alertas criticas (CLONACION) del evento 3 usando el indice secundario idx_alerta_motivo
SELECT fecha_hora, id_entrada, id_puerta
  FROM alertas_fraude_por_evento
 WHERE id_evento = 3 AND motivo = 'CLONACION';

-- ---------------------------------------------------------------------
-- Integrante 4: CURI MAYTA, CARSON JOSE
-- Pregunta: "Cuantas lecturas hubo por resultado (VALIDO, DUPLICADO,
--            QR_VENCIDO) en el evento 1 y cuantas por evento/dia?"
-- ---------------------------------------------------------------------
SELECT uda_conteo_por_resultado(resultado) AS conteo_por_resultado
  FROM lecturas_qr_por_evento
 WHERE id_evento = 1 AND fecha = '2026-12-15';

-- GROUP BY sobre la clave de particion (agregacion por evento y dia)
SELECT id_evento, fecha, COUNT(*) AS lecturas, uda_latencia_promedio(latencia_ms) AS lat_prom_ms
  FROM lecturas_qr_por_evento
 GROUP BY id_evento, fecha
 LIMIT 10;

-- Dispositivos usados en el evento 1 (auditoria) via indice idx_lectura_dispositivo
SELECT fecha_hora, id_puerta, resultado
  FROM lecturas_qr_por_evento
 WHERE id_evento = 1 AND fecha = '2026-12-15' AND id_dispositivo = 'TAB-001';
