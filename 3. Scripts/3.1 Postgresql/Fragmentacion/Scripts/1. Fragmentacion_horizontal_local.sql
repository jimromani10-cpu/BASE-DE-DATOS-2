-- =====================================================================
-- EventoPe | PostgreSQL 16 | Fragmentacion\Scripts\1. Fragmentacion_horizontal_local.sql
-- Tabla fragmentada : eventope.transaccion_compra
-- Tipo              : horizontal primaria, PARTITION BY LIST (macro_region)
-- Criterio          : macro_region del recinto donde se realiza el evento.
--   Las compras se consultan y liquidan casi siempre por region (ventas
--   de un evento, reportes regionales) y la carga se reparte de forma
--   natural en 4 fragmentos disjuntos + 1 fragmento DEFAULT de control.
-- Fragmentacion derivada: entrada_digital lleva la misma clave
--   (id_transaccion, macro_region) para unirse sin cruzar fragmentos.
-- Fragmentacion vertical logica: usuario -> columnas sin PII para BI
--   (GRANT por columnas en 5. Usuario.sql).
-- =====================================================================
SET search_path TO eventope, public;
\pset footer off

\echo '=== 1) Definicion de fragmentos y su condicion de pertenencia ==='
SELECT c.relname                                   AS fragmento,
       pg_get_expr(c.relpartbound, c.oid)          AS condicion_pertenencia,
       pg_size_pretty(pg_total_relation_size(c.oid)) AS tamano
  FROM pg_inherits i
  JOIN pg_class c ON c.oid = i.inhrelid
 WHERE i.inhparent = 'eventope.transaccion_compra'::regclass
 ORDER BY c.relname;

\echo '=== 2) Distribucion de filas por fragmento ==='
SELECT tableoid::regclass AS fragmento, count(*) AS filas,
       round(100.0 * count(*) / sum(count(*)) OVER (), 2) AS pct
  FROM transaccion_compra
 GROUP BY 1 ORDER BY 1;

\echo '=== 3) Completitud y disyuncion: cada fila esta en un solo fragmento ==='
SELECT (SELECT count(*) FROM transaccion_compra) AS total_tabla,
       (SELECT count(*) FROM transaccion_compra_lima)
     + (SELECT count(*) FROM transaccion_compra_norte)
     + (SELECT count(*) FROM transaccion_compra_sur)
     + (SELECT count(*) FROM transaccion_compra_centro)
     + (SELECT count(*) FROM transaccion_compra_default) AS suma_fragmentos;

\echo '=== 4) Reconstruccion: la tabla padre equivale a la UNION ALL de fragmentos ==='
EXPLAIN (COSTS OFF) SELECT count(*) FROM transaccion_compra;

\echo '=== 5) Poda de fragmentos (partition pruning): solo se lee NORTE ==='
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF)
SELECT macro_region, count(*), sum(total)
  FROM transaccion_compra
 WHERE macro_region = 'NORTE'
 GROUP BY macro_region;

\echo '=== 6) Enrutamiento automatico: una compra en Cusco se guarda en el fragmento SUR ==='
SELECT z.id_zona AS zona_cusco
  FROM zona_entrada z JOIN evento_cultural e ON e.id_evento = z.id_evento
  JOIN recinto r ON r.id_recinto = e.id_recinto
 WHERE r.id_region = 13 AND e.estado = 'PUBLICADO' AND z.stock_disponible > 0
 ORDER BY z.id_zona LIMIT 1 \gset
CALL sp_registrar_compra(2, :zona_cusco, 1, 'PLIN', NULL);
SELECT tableoid::regclass AS fragmento, id_transaccion, macro_region, total
  FROM transaccion_compra ORDER BY id_transaccion DESC LIMIT 1;

\echo '=== 7) Fragmentacion derivada: entradas de la compra en el mismo fragmento logico ==='
SELECT e.macro_region, count(*) AS entradas
  FROM entrada_digital e
  JOIN transaccion_compra t USING (id_transaccion, macro_region)
 GROUP BY e.macro_region ORDER BY 1;
