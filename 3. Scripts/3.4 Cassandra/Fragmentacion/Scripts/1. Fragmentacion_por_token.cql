-- =====================================================================
-- EventoPe | Cassandra 4.1 | Fragmentacion/Scripts/1. Fragmentacion_por_token.cql
-- En Cassandra la fragmentacion HORIZONTAL es nativa: cada fila se asigna a
-- un rango del anillo segun token = Murmur3(clave de particion).
--   * lecturas_qr_por_evento : fragmento = (id_evento, fecha) -> 1 particion por evento y dia
--   * entradas_por_usuario   : fragmento = id_usuario
--   * alertas_fraude_por_evento / aforo_por_puerta : fragmento = id_evento
-- Ademas, NetworkTopologyStrategy ubica una replica completa por datacenter
-- (dc_lima / dc_regiones) => asignacion geografica de los fragmentos.
-- Ejecutar despues de "6. Data.cql". Complemento en el host:
--   docker exec cass1 nodetool ring eventope_ks
--   docker exec cass1 nodetool describering eventope_ks
--   docker exec cass1 nodetool tablestats eventope_ks.lecturas_qr_por_evento
--   docker exec cass1 nodetool getendpoints eventope_ks lecturas_qr_por_evento 1:2026-12-15
-- =====================================================================
USE eventope_ks;
CONSISTENCY LOCAL_ONE;

-- 1) Token (posicion en el anillo) de cada fragmento de lecturas.
--    Los fragmentos se recorren en orden de token, no de id_evento.
SELECT DISTINCT id_evento, fecha, token(id_evento, fecha) AS token_fragmento
  FROM lecturas_qr_por_evento
 LIMIT 15;

-- 2) Equilibrio del particionador Murmur3 (rango -2^63 .. 2^63-1):
--    filas en la mitad negativa vs positiva del anillo
SELECT COUNT(*) AS filas_rango_negativo FROM lecturas_qr_por_evento WHERE token(id_evento, fecha) <  0;
SELECT COUNT(*) AS filas_rango_positivo FROM lecturas_qr_por_evento WHERE token(id_evento, fecha) >= 0;

-- 3) Tamano de cada fragmento (filas por particion) - se mantiene acotado
--    porque la clave incluye la fecha (evita particiones gigantes)
SELECT id_evento, fecha, COUNT(*) AS filas_en_fragmento
  FROM lecturas_qr_por_evento
 GROUP BY id_evento, fecha
 LIMIT 15;

-- 4) Fragmentacion de entradas por usuario: token de los asistentes 1..5
SELECT id_usuario, token(id_usuario) AS token_fragmento, COUNT(*) AS entradas
  FROM entradas_por_usuario
 WHERE id_usuario IN (1, 2, 3, 4, 5)
 GROUP BY id_usuario;

-- 5) Acceso a UN solo fragmento (consulta eficiente: el coordinador va
--    directo al nodo/replica duena del token)
TRACING ON;
SELECT COUNT(*) FROM lecturas_qr_por_evento WHERE id_evento = 1 AND fecha = '2026-12-15';
TRACING OFF;

-- 6) Ubicacion geografica de los fragmentos: 1 replica en cada datacenter
SELECT keyspace_name, replication FROM system_schema.keyspaces WHERE keyspace_name = 'eventope_ks';
SELECT data_center, rack, release_version FROM system.local;
SELECT peer, data_center, rack FROM system.peers;
