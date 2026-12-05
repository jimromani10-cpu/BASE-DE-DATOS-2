-- =====================================================================
-- EventoPe | Oracle 21c XE | 3. Indices.sql   (conectar como EVENTOPE_FIN)
-- Un indice por integrante. La demostracion con SET AUTOTRACE ON y los
-- tiempos ANTES / DESPUES / MEJORA esta en "8. Pruebas.sql".
-- =====================================================================
SET ECHO ON
SET SQLBLANKLINES ON
WHENEVER SQLERROR CONTINUE

-- Integrante 1: ROMANI PARIONA, JIM MENLY
-- Indice COMPUESTO: liquidaciones de un organizador por estado (tesoreria)
CREATE INDEX idx_liq_org_estado
    ON liquidacion_organizador (id_organizador, estado);

-- Integrante 2: GUTIERREZ MENDOZA, ANGIE CELESTE
-- Indice BASADO EN FUNCION: busqueda de organizador sin distinguir mayusculas
CREATE INDEX idx_orgfin_razon_upper
    ON organizador_fin (UPPER(razon_social));

-- Integrante 3: PAICO LAZARO, SAMUEL JESUS
-- Indice LOCAL (un segmento por particion mensual) sobre la tabla fragmentada
CREATE INDEX idx_comp_org_fecha
    ON comprobante_electronico (id_organizador, fecha_emision) LOCAL;

-- Integrante 4: CURI MAYTA, CARSON JOSE
-- Indice GLOBAL sobre la tabla fragmentada por region: ventas pendientes de un evento
CREATE INDEX idx_ventas_evento_liq
    ON ventas_conciliadas (id_evento, id_liquidacion);

-- Verificacion
SELECT index_name, table_name, index_type, partitioned, status
  FROM user_indexes
 WHERE index_name LIKE 'IDX_%'
 ORDER BY table_name, index_name;
