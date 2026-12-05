-- =====================================================================
-- EventoPe | Cassandra 4.1 | 3. Indices.cql
-- Indices secundarios (uno por integrante). Permiten filtrar por columnas
-- que no son clave sin usar ALLOW FILTERING. La demostracion con TRACING
-- (ANTES / DESPUES / MEJORA) esta en "8. Pruebas_Indices.sh".
-- =====================================================================
USE eventope_ks;

-- Integrante 1: ROMANI PARIONA, JIM MENLY
-- Entradas por estado (soporte: buscar entradas ANULADAS para reembolsos)
CREATE INDEX IF NOT EXISTS idx_entrada_estado ON entradas_por_usuario (estado);

-- Integrante 2: GUTIERREZ MENDOZA, ANGIE CELESTE
-- Lecturas por resultado (panel de rechazos)
CREATE INDEX IF NOT EXISTS idx_lectura_resultado ON lecturas_qr_por_evento (resultado);

-- Integrante 3: PAICO LAZARO, SAMUEL JESUS
-- Alertas por motivo (CLONACION, DUPLICADO, QR_VENCIDO)
CREATE INDEX IF NOT EXISTS idx_alerta_motivo ON alertas_fraude_por_evento (motivo);

-- Integrante 4: CURI MAYTA, CARSON JOSE
-- Lecturas por dispositivo (auditoria de una tablet sospechosa)
CREATE INDEX IF NOT EXISTS idx_lectura_dispositivo ON lecturas_qr_por_evento (id_dispositivo);

SELECT keyspace_name, table_name, index_name, kind, options
  FROM system_schema.indexes WHERE keyspace_name = 'eventope_ks';
