-- =====================================================================
-- EventoPe | PostgreSQL 16 | 3. Indices.sql
-- Un indice por integrante. La demostracion ANTES/DESPUES (EXPLAIN
-- ANALYZE BUFFERS + tiempos promedio) esta en "8. Pruebas.sql".
-- =====================================================================
\set ON_ERROR_STOP on
SET search_path TO eventope, public;

-- Integrante 1: ROMANI PARIONA, JIM MENLY
-- Indice PARCIAL: solo eventos PUBLICADOS ordenados por fecha (catalogo publico)
CREATE INDEX IF NOT EXISTS idx_evento_publicado_fecha
    ON evento_cultural (fecha_inicio)
 WHERE estado = 'PUBLICADO';

-- Integrante 2: GUTIERREZ MENDOZA, ANGIE CELESTE
-- Indice COMPUESTO sobre la tabla particionada (se crea en cada fragmento)
-- Historial de compras de un asistente ("Mis compras")
CREATE INDEX IF NOT EXISTS idx_trx_usuario_fecha
    ON transaccion_compra (id_usuario, fecha_compra DESC);

-- Integrante 3: PAICO LAZARO, SAMUEL JESUS
-- Indice COMPUESTO para el panel anti-fraude de puerta (evento, resultado, hora)
CREATE INDEX IF NOT EXISTS idx_acceso_evento_resultado
    ON control_acceso_puerta (id_evento, resultado, fecha_hora);

-- Integrante 4: CURI MAYTA, CARSON JOSE
-- Indice de EXPRESION: inicio de sesion por correo sin distinguir mayusculas
CREATE INDEX IF NOT EXISTS idx_usuario_email_lower
    ON usuario (lower(email));

-- Verificacion
SELECT tablename, indexname, indexdef
  FROM pg_indexes
 WHERE schemaname = 'eventope' AND indexname LIKE 'idx_%'
 ORDER BY tablename, indexname;
