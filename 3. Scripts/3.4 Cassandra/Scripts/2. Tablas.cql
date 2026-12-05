-- =====================================================================
-- EventoPe | Cassandra 4.1 | 2. Tablas.cql
-- Diseno orientado a consultas (query-first): una tabla por patron de acceso.
-- 5 tablas en el keyspace eventope_ks.
-- =====================================================================
USE eventope_ks;

-- Q1: "Lecturas de QR de un evento en un dia, de la mas reciente a la mas antigua"
--     Particion (id_evento, fecha) acota el tamano de cada particion por dia.
CREATE TABLE IF NOT EXISTS lecturas_qr_por_evento (
  id_evento      int,
  fecha          date,
  fecha_hora     timestamp,
  id_lectura     timeuuid,
  id_entrada     text,
  id_puerta      text,
  id_dispositivo text,
  resultado      text,
  latencia_ms    int,
  PRIMARY KEY ((id_evento, fecha), fecha_hora, id_lectura)
) WITH CLUSTERING ORDER BY (fecha_hora DESC, id_lectura ASC)
  AND comment = 'Lecturas de QR en puerta por evento y dia (alta escritura)';

-- Q2: "Mis entradas" en la app del asistente, de la compra mas reciente a la mas antigua
CREATE TABLE IF NOT EXISTS entradas_por_usuario (
  id_usuario    bigint,
  fecha_compra  timestamp,
  id_entrada    uuid,
  id_evento     int,
  nombre_evento text,
  zona          text,
  precio        decimal,
  estado        text,
  codigo_serie  text,
  PRIMARY KEY ((id_usuario), fecha_compra, id_entrada)
) WITH CLUSTERING ORDER BY (fecha_compra DESC, id_entrada ASC)
  AND comment = 'Entradas de cada asistente (lectura desde la app movil)';

-- Q3: "Token vigente del QR dinamico de una entrada" (expira solo: TTL 30 s)
CREATE TABLE IF NOT EXISTS qr_token_activo (
  id_entrada    uuid PRIMARY KEY,
  id_evento     int,
  token_qr      text,
  version_clave int,
  generado      timestamp
) WITH default_time_to_live = 30
  AND comment = 'Token rotativo del QR; caduca automaticamente por TTL';

-- Q4: "Aforo en tiempo real: ingresos y rechazos por puerta de un evento"
CREATE TABLE IF NOT EXISTS aforo_por_puerta (
  id_evento int,
  id_puerta text,
  ingresos  counter,
  rechazos  counter,
  PRIMARY KEY ((id_evento), id_puerta)
) WITH comment = 'Contadores distribuidos de ingresos y rechazos';

-- Q5: "Alertas de fraude de un evento, las mas recientes primero"
CREATE TABLE IF NOT EXISTS alertas_fraude_por_evento (
  id_evento      int,
  fecha_hora     timestamp,
  id_entrada     text,
  motivo         text,
  id_puerta      text,
  id_dispositivo text,
  severidad      int,
  PRIMARY KEY ((id_evento), fecha_hora, id_entrada)
) WITH CLUSTERING ORDER BY (fecha_hora DESC, id_entrada ASC)
  AND comment = 'Intentos sospechosos (duplicados, QR vencido, clonacion)';

DESCRIBE TABLES;
