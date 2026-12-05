-- =====================================================================
-- EventoPe | PostgreSQL 16 | Fragmentacion\Scripts\2. Nodos_remotos.sql
-- Se ejecuta en CADA nodo remoto (base eventope_frag):
--   docker exec pg-nodo-norte psql -U postgres -d eventope_frag -f /tmp/s/f2.sql
--   docker exec pg-nodo-sur   psql -U postgres -d eventope_frag -f /tmp/s/f2.sql
-- Cada nodo crea solo los fragmentos que le corresponden segun su nombre.
--   pg-nodo-norte : F2 NORTE
--   pg-nodo-sur   : F3 SUR y F4 CENTRO_ORIENTE
-- =====================================================================
\set ON_ERROR_STOP on

DROP TABLE IF EXISTS trx_norte, trx_sur, trx_centro;

DO $$
DECLARE
  v_nodo TEXT := current_setting('cluster_name', true);
  v_ddl  TEXT := '(
     id_transaccion BIGINT        NOT NULL PRIMARY KEY,
     macro_region   VARCHAR(15)   NOT NULL CHECK (macro_region = %L),
     id_usuario     BIGINT        NOT NULL,
     id_evento      INT           NOT NULL,
     fecha_compra   TIMESTAMPTZ   NOT NULL,
     cantidad       SMALLINT      NOT NULL,
     total          NUMERIC(12,2) NOT NULL,
     medio_pago     VARCHAR(15)   NOT NULL,
     estado         VARCHAR(10)   NOT NULL)';
BEGIN
  IF v_nodo = 'nodo_norte' THEN
    EXECUTE format('CREATE TABLE trx_norte ' || v_ddl, 'NORTE');
    RAISE NOTICE 'Nodo NORTE: creado fragmento trx_norte';
  ELSIF v_nodo = 'nodo_sur' THEN
    EXECUTE format('CREATE TABLE trx_sur '    || v_ddl, 'SUR');
    EXECUTE format('CREATE TABLE trx_centro ' || v_ddl, 'CENTRO_ORIENTE');
    RAISE NOTICE 'Nodo SUR: creados fragmentos trx_sur y trx_centro';
  ELSE
    RAISE EXCEPTION 'cluster_name desconocido: % (usar nodo_norte o nodo_sur)', v_nodo;
  END IF;
END $$;

SELECT current_setting('cluster_name') AS nodo, table_name
  FROM information_schema.tables WHERE table_schema = 'public' ORDER BY 2;
