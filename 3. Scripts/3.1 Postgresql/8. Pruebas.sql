-- =====================================================================
-- EventoPe | PostgreSQL 16 | 8. Pruebas.sql
-- Evidencias: procedimientos, usuarios, fragmentacion e INDICES con
-- EXPLAIN (ANALYZE, BUFFERS) y tiempo promedio ANTES / DESPUES / MEJORA %.
-- Ejecutar con psql (usa \gset y \!):  psql -U postgres -d eventope -f "8. Pruebas.sql"
-- =====================================================================
SET search_path TO eventope, public;
\pset footer off
\timing on

\echo '################ 1. PROCEDIMIENTOS Y FUNCIONES ################'
\echo '--- Integrante 1: sp_registrar_compra (usuario 1 compra 2 entradas VIP del evento 1) ---'
SELECT id_zona AS zona_vip FROM zona_entrada WHERE id_evento = 1 AND nombre = 'VIP' \gset
SELECT stock_disponible AS stock_antes FROM zona_entrada WHERE id_zona = :zona_vip;
CALL sp_registrar_compra(1, :zona_vip, 2, 'YAPE', NULL);
SELECT stock_disponible AS stock_despues FROM zona_entrada WHERE id_zona = :zona_vip;
SELECT id_transaccion, macro_region, cantidad, subtotal, comision, total, estado
  FROM transaccion_compra ORDER BY id_transaccion DESC LIMIT 1;
\echo '--- Caso de error: cantidad fuera de rango (se espera ERROR) ---'
CALL sp_registrar_compra(2, :zona_vip, 9, 'TARJETA', NULL);
\echo '--- Caso de error: zona inexistente (se espera ERROR) ---'
CALL sp_registrar_compra(2, 999999, 1, 'TARJETA', NULL);

\echo '--- Integrante 2: fn_resumen_ventas_evento(1) ---'
SELECT * FROM fn_resumen_ventas_evento(1);

\echo '--- Integrante 3: sp_registrar_acceso (VALIDO, DUPLICADO, NO_EXISTE) ---'
SELECT ed.id_entrada AS id_entrada_prueba
  FROM entrada_digital ed JOIN zona_entrada z ON z.id_zona = ed.id_zona
 WHERE z.id_evento = 1 AND ed.estado = 'VALIDA'
 ORDER BY ed.fecha_emision DESC LIMIT 1 \gset
CALL sp_registrar_acceso(:'id_entrada_prueba'::uuid, 1, 'P-1', 'TAB-001', true, NULL);
CALL sp_registrar_acceso(:'id_entrada_prueba'::uuid, 1, 'P-2', 'TAB-007', true, NULL);
CALL sp_registrar_acceso(gen_random_uuid(),          1, 'P-1', 'TAB-001', true, NULL);

\echo '--- Integrante 4: sp_anular_compra (anula la ultima compra no usada) ---'
SELECT t.id_transaccion AS trx_anular
  FROM transaccion_compra t
 WHERE t.estado = 'PAGADA'
   AND NOT EXISTS (SELECT 1 FROM entrada_digital e
                    WHERE e.id_transaccion = t.id_transaccion AND e.estado = 'USADA')
   AND EXISTS (SELECT 1 FROM entrada_digital e WHERE e.id_transaccion = t.id_transaccion)
 ORDER BY t.id_transaccion DESC LIMIT 1 \gset
CALL sp_anular_compra(:trx_anular, 'Solicitud del cliente (prueba)', NULL);
SELECT id_transaccion, estado, motivo_anulacion FROM transaccion_compra WHERE id_transaccion = :trx_anular;
\echo '--- Caso de error: volver a anular la misma compra (se espera ERROR) ---'
CALL sp_anular_compra(:trx_anular, 'Reintento', NULL);

\echo '################ 2. USUARIOS: inicio de sesion y privilegios ################'
\! PGPASSWORD=Ventas_2026   psql -h localhost -U app_ventas      -d eventope -c "SELECT current_user, count(*) AS eventos_visibles FROM eventope.evento_cultural"
\! PGPASSWORD=Ventas_2026   psql -h localhost -U app_ventas      -d eventope -c "DELETE FROM eventope.usuario" 2>&1
\! PGPASSWORD=Puerta_2026   psql -h localhost -U app_puerta      -d eventope -c "SELECT current_user, count(*) AS entradas FROM eventope.entrada_digital" 2>&1
\! PGPASSWORD=Puerta_2026   psql -h localhost -U app_puerta      -d eventope -c "SELECT * FROM eventope.transaccion_compra LIMIT 1" 2>&1
\! PGPASSWORD=Analista_2026 psql -h localhost -U analista_bi     -d eventope -c "SELECT current_user, nse, count(*) FROM eventope.usuario GROUP BY nse ORDER BY nse" 2>&1
\! PGPASSWORD=Analista_2026 psql -h localhost -U analista_bi     -d eventope -c "SELECT nombres, email FROM eventope.usuario LIMIT 1" 2>&1
\! PGPASSWORD=Backup_2026   psql -h localhost -U operador_backup -d eventope -c "SELECT current_user, count(*) AS transacciones FROM eventope.transaccion_compra" 2>&1
\! PGPASSWORD=Backup_2026   psql -h localhost -U operador_backup -d eventope -c "UPDATE eventope.region SET nombre = nombre" 2>&1

\echo '################ 3. FRAGMENTACION (PARTITION BY LIST macro_region) ################'
SELECT tableoid::regclass AS fragmento, count(*) AS filas, sum(total) AS monto
  FROM transaccion_compra GROUP BY 1 ORDER BY 1;
\echo '--- Poda de particiones: solo se lee el fragmento SUR ---'
EXPLAIN (ANALYZE, COSTS OFF) SELECT count(*) FROM transaccion_compra WHERE macro_region = 'SUR';

\echo '################ 4. INDICES: ANTES vs DESPUES ################'
-- Tabla de resultados y utilitarios de medicion
DROP TABLE IF EXISTS demo_indice_resultado;
CREATE TABLE demo_indice_resultado (
  indice      VARCHAR(40) PRIMARY KEY,
  autor       VARCHAR(60) NOT NULL,
  ms_antes    NUMERIC(12,3),
  ms_despues  NUMERIC(12,3),
  mejora_pct  NUMERIC(6,2),
  medido_en   TIMESTAMPTZ DEFAULT now()
);

-- Ejecuta la consulta p_rep veces (tras 3 de calentamiento) y devuelve el promedio en ms
CREATE OR REPLACE FUNCTION fn_medir_consulta(p_sql TEXT, p_rep INT DEFAULT 30)
RETURNS NUMERIC LANGUAGE plpgsql AS $$
DECLARE t0 TIMESTAMPTZ; i INT;
BEGIN
  FOR i IN 1..3 LOOP EXECUTE p_sql; END LOOP;
  t0 := clock_timestamp();
  FOR i IN 1..p_rep LOOP EXECUTE p_sql; END LOOP;
  RETURN round((extract(epoch FROM clock_timestamp() - t0) * 1000 / p_rep)::numeric, 3);
END $$;

-- Mide sin indice, crea el indice, vuelve a medir y guarda el resultado
CREATE OR REPLACE PROCEDURE sp_demo_indice(p_indice TEXT, p_autor TEXT, p_tabla TEXT,
                                           p_ddl TEXT, p_sql TEXT)
LANGUAGE plpgsql AS $$
DECLARE v_antes NUMERIC; v_despues NUMERIC; v_mejora NUMERIC;
BEGIN
  EXECUTE format('DROP INDEX IF EXISTS eventope.%I', p_indice);
  EXECUTE format('ANALYZE eventope.%I', p_tabla);
  v_antes := fn_medir_consulta(p_sql);
  EXECUTE p_ddl;
  EXECUTE format('ANALYZE eventope.%I', p_tabla);
  v_despues := fn_medir_consulta(p_sql);
  v_mejora := round(100 * (v_antes - v_despues) / NULLIF(v_antes, 0), 2);
  INSERT INTO demo_indice_resultado (indice, autor, ms_antes, ms_despues, mejora_pct)
  VALUES (p_indice, p_autor, v_antes, v_despues, v_mejora)
  ON CONFLICT (indice) DO UPDATE SET ms_antes = EXCLUDED.ms_antes, ms_despues = EXCLUDED.ms_despues,
                                     mejora_pct = EXCLUDED.mejora_pct, medido_en = now();
  RAISE NOTICE '% | Tiempo ANTES: % ms | DESPUES: % ms | Mejora: % %%', p_indice, v_antes, v_despues, v_mejora;
END $$;

-- ---------- Indice 1 (Integrante 1): idx_evento_publicado_fecha ----------
DROP INDEX IF EXISTS idx_evento_publicado_fecha;
ANALYZE evento_cultural;
\echo '--- ANTES (sin indice) ---'
EXPLAIN (ANALYZE, BUFFERS)
SELECT id_evento, nombre, fecha_inicio FROM evento_cultural
 WHERE estado = 'PUBLICADO' AND fecha_inicio >= timestamptz '2026-01-01 00:00-05'
 ORDER BY fecha_inicio LIMIT 20;
CREATE INDEX idx_evento_publicado_fecha ON evento_cultural (fecha_inicio) WHERE estado = 'PUBLICADO';
ANALYZE evento_cultural;
\echo '--- DESPUES (con indice) ---'
EXPLAIN (ANALYZE, BUFFERS)
SELECT id_evento, nombre, fecha_inicio FROM evento_cultural
 WHERE estado = 'PUBLICADO' AND fecha_inicio >= timestamptz '2026-01-01 00:00-05'
 ORDER BY fecha_inicio LIMIT 20;
CALL sp_demo_indice('idx_evento_publicado_fecha', 'ROMANI PARIONA, JIM MENLY', 'evento_cultural',
  $q$CREATE INDEX idx_evento_publicado_fecha ON eventope.evento_cultural (fecha_inicio) WHERE estado = 'PUBLICADO'$q$,
  $q$SELECT id_evento, nombre, fecha_inicio FROM eventope.evento_cultural
      WHERE estado = 'PUBLICADO' AND fecha_inicio >= timestamptz '2026-01-01 00:00-05'
      ORDER BY fecha_inicio LIMIT 20$q$);

-- ---------- Indice 2 (Integrante 2): idx_trx_usuario_fecha ----------
DROP INDEX IF EXISTS idx_trx_usuario_fecha;
ANALYZE transaccion_compra;
\echo '--- ANTES (sin indice) ---'
EXPLAIN (ANALYZE, BUFFERS)
SELECT id_transaccion, id_evento, total, fecha_compra FROM transaccion_compra
 WHERE id_usuario = 4321 ORDER BY fecha_compra DESC LIMIT 10;
CREATE INDEX idx_trx_usuario_fecha ON transaccion_compra (id_usuario, fecha_compra DESC);
ANALYZE transaccion_compra;
\echo '--- DESPUES (con indice) ---'
EXPLAIN (ANALYZE, BUFFERS)
SELECT id_transaccion, id_evento, total, fecha_compra FROM transaccion_compra
 WHERE id_usuario = 4321 ORDER BY fecha_compra DESC LIMIT 10;
CALL sp_demo_indice('idx_trx_usuario_fecha', 'GUTIERREZ MENDOZA, ANGIE CELESTE', 'transaccion_compra',
  $q$CREATE INDEX idx_trx_usuario_fecha ON eventope.transaccion_compra (id_usuario, fecha_compra DESC)$q$,
  $q$SELECT id_transaccion, id_evento, total, fecha_compra FROM eventope.transaccion_compra
      WHERE id_usuario = 4321 ORDER BY fecha_compra DESC LIMIT 10$q$);

-- ---------- Indice 3 (Integrante 3): idx_acceso_evento_resultado ----------
DROP INDEX IF EXISTS idx_acceso_evento_resultado;
ANALYZE control_acceso_puerta;
\echo '--- ANTES (sin indice) ---'
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM control_acceso_puerta
 WHERE id_evento = 1 AND resultado = 'QR_VENCIDO'
   AND fecha_hora BETWEEN timestamptz '2026-12-15 20:00-05' AND timestamptz '2026-12-15 22:00-05';
CREATE INDEX idx_acceso_evento_resultado ON control_acceso_puerta (id_evento, resultado, fecha_hora);
ANALYZE control_acceso_puerta;
\echo '--- DESPUES (con indice) ---'
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM control_acceso_puerta
 WHERE id_evento = 1 AND resultado = 'QR_VENCIDO'
   AND fecha_hora BETWEEN timestamptz '2026-12-15 20:00-05' AND timestamptz '2026-12-15 22:00-05';
CALL sp_demo_indice('idx_acceso_evento_resultado', 'PAICO LAZARO, SAMUEL JESUS', 'control_acceso_puerta',
  $q$CREATE INDEX idx_acceso_evento_resultado ON eventope.control_acceso_puerta (id_evento, resultado, fecha_hora)$q$,
  $q$SELECT count(*) FROM eventope.control_acceso_puerta
      WHERE id_evento = 1 AND resultado = 'QR_VENCIDO'
        AND fecha_hora BETWEEN timestamptz '2026-12-15 20:00-05' AND timestamptz '2026-12-15 22:00-05'$q$);

-- ---------- Indice 4 (Integrante 4): idx_usuario_email_lower ----------
DROP INDEX IF EXISTS idx_usuario_email_lower;
ANALYZE usuario;
\echo '--- ANTES (sin indice) ---'
EXPLAIN (ANALYZE, BUFFERS)
SELECT id_usuario, nombres, apellidos FROM usuario WHERE lower(email) = 'user77777@carga.eventope.test';
CREATE INDEX idx_usuario_email_lower ON usuario (lower(email));
ANALYZE usuario;
\echo '--- DESPUES (con indice) ---'
EXPLAIN (ANALYZE, BUFFERS)
SELECT id_usuario, nombres, apellidos FROM usuario WHERE lower(email) = 'user77777@carga.eventope.test';
CALL sp_demo_indice('idx_usuario_email_lower', 'CURI MAYTA, CARSON JOSE', 'usuario',
  $q$CREATE INDEX idx_usuario_email_lower ON eventope.usuario (lower(email))$q$,
  $q$SELECT id_usuario, nombres, apellidos FROM eventope.usuario
      WHERE lower(email) = 'user77777@carga.eventope.test'$q$);

\echo '################ RESUMEN DE INDICES (copiar al informe) ################'
SELECT indice, autor,
       ms_antes   AS "Tiempo ANTES (ms)",
       ms_despues AS "Tiempo DESPUES (ms)",
       mejora_pct AS "Mejora (%)"
  FROM demo_indice_resultado ORDER BY medido_en;
