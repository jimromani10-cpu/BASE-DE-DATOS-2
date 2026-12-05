-- =====================================================================
-- EventoPe | PostgreSQL 16 | Fragmentacion\Scripts\3. Coordinador_fragmentacion_distribuida.sql
-- Se ejecuta en el COORDINADOR (pg-primary, base eventope) despues de
-- "2. Nodos_remotos.sql". Distribuye fisicamente los fragmentos:
--   F1 LIMA           -> local en pg-primary
--   F2 NORTE          -> pg-nodo-norte (postgres_fdw)
--   F3 SUR            -> pg-nodo-sur   (postgres_fdw)
--   F4 CENTRO_ORIENTE -> pg-nodo-sur   (postgres_fdw)
-- La aplicacion consulta una sola tabla (transparencia de fragmentacion).
-- =====================================================================
\set ON_ERROR_STOP on
SET search_path TO eventope, public;
\pset footer off

DROP SCHEMA IF EXISTS distribuida CASCADE;
DROP SERVER IF EXISTS srv_nodo_norte CASCADE;
DROP SERVER IF EXISTS srv_nodo_sur CASCADE;

CREATE SERVER srv_nodo_norte FOREIGN DATA WRAPPER postgres_fdw
  OPTIONS (host 'pg-nodo-norte', port '5432', dbname 'eventope_frag', batch_size '500');
CREATE SERVER srv_nodo_sur FOREIGN DATA WRAPPER postgres_fdw
  OPTIONS (host 'pg-nodo-sur', port '5432', dbname 'eventope_frag', batch_size '500');

CREATE USER MAPPING FOR postgres SERVER srv_nodo_norte OPTIONS (user 'postgres', password 'Admin_2026');
CREATE USER MAPPING FOR postgres SERVER srv_nodo_sur   OPTIONS (user 'postgres', password 'Admin_2026');

CREATE SCHEMA distribuida;

CREATE TABLE distribuida.transaccion_compra_dist (
  id_transaccion BIGINT        NOT NULL,
  macro_region   VARCHAR(15)   NOT NULL,
  id_usuario     BIGINT        NOT NULL,
  id_evento      INT           NOT NULL,
  fecha_compra   TIMESTAMPTZ   NOT NULL,
  cantidad       SMALLINT      NOT NULL,
  total          NUMERIC(12,2) NOT NULL,
  medio_pago     VARCHAR(15)   NOT NULL,
  estado         VARCHAR(10)   NOT NULL
) PARTITION BY LIST (macro_region);

CREATE TABLE distribuida.f1_lima
  PARTITION OF distribuida.transaccion_compra_dist FOR VALUES IN ('LIMA');

CREATE FOREIGN TABLE distribuida.f2_norte
  PARTITION OF distribuida.transaccion_compra_dist FOR VALUES IN ('NORTE')
  SERVER srv_nodo_norte OPTIONS (schema_name 'public', table_name 'trx_norte');

CREATE FOREIGN TABLE distribuida.f3_sur
  PARTITION OF distribuida.transaccion_compra_dist FOR VALUES IN ('SUR')
  SERVER srv_nodo_sur OPTIONS (schema_name 'public', table_name 'trx_sur');

CREATE FOREIGN TABLE distribuida.f4_centro
  PARTITION OF distribuida.transaccion_compra_dist FOR VALUES IN ('CENTRO_ORIENTE')
  SERVER srv_nodo_sur OPTIONS (schema_name 'public', table_name 'trx_centro');

\echo '=== Carga: las compras de negocio (PARTE A) se enrutan a su nodo ==='
INSERT INTO distribuida.transaccion_compra_dist
SELECT t.id_transaccion, t.macro_region, t.id_usuario, t.id_evento, t.fecha_compra,
       t.cantidad, t.total, t.medio_pago, t.estado
  FROM eventope.transaccion_compra t
  JOIN eventope.usuario u ON u.id_usuario = t.id_usuario
 WHERE u.email LIKE '%@correo.eventope.test';

\echo '=== Distribucion de filas por fragmento y nodo ==='
SELECT c.relname AS fragmento,
       CASE c.relkind WHEN 'f' THEN fs.srvname ELSE 'pg-primary (local)' END AS ubicacion,
       pg_get_expr(c.relpartbound, c.oid) AS condicion
  FROM pg_inherits i
  JOIN pg_class c ON c.oid = i.inhrelid
  LEFT JOIN pg_foreign_table ft ON ft.ftrelid = c.oid
  LEFT JOIN pg_foreign_server fs ON fs.oid = ft.ftserver
 WHERE i.inhparent = 'distribuida.transaccion_compra_dist'::regclass
 ORDER BY 1;

SELECT tableoid::regclass AS fragmento, count(*) AS filas, sum(total) AS monto
  FROM distribuida.transaccion_compra_dist GROUP BY 1 ORDER BY 1;

\echo '=== Consulta localizada: solo viaja al nodo SUR (Foreign Scan + Remote SQL) ==='
EXPLAIN (VERBOSE, COSTS OFF)
SELECT count(*), sum(total) FROM distribuida.transaccion_compra_dist WHERE macro_region = 'SUR';
SELECT count(*) AS compras_sur, sum(total) AS monto_sur
  FROM distribuida.transaccion_compra_dist WHERE macro_region = 'SUR';

\echo '=== Consulta global: reconstruye la relacion con los 4 fragmentos ==='
SELECT macro_region, count(*) AS compras, sum(total) AS monto
  FROM distribuida.transaccion_compra_dist GROUP BY macro_region ORDER BY 1;

\echo '=== Insercion transparente: una compra NORTE se guarda en pg-nodo-norte ==='
INSERT INTO distribuida.transaccion_compra_dist
VALUES (999001, 'NORTE', 1, 4, now(), 2, 320.00, 'YAPE', 'PAGADA');
SELECT * FROM distribuida.f2_norte WHERE id_transaccion = 999001;
