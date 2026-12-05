-- =====================================================================
-- EventoPe | PostgreSQL 16 | 5. Usuario.sql
-- Roles (grupos de privilegios) + 1 usuario por integrante.
-- Principio de privilegios minimos: las apps solo ejecutan procedimientos.
-- Ejecutar como postgres en la base eventope.
-- Contrasenas SOLO de laboratorio: cambiarlas fuera del entorno de pruebas.
-- =====================================================================
\set ON_ERROR_STOP on
SET search_path TO eventope, public;

-- Limpieza para poder re-ejecutar el script
DO $$
DECLARE r TEXT;
BEGIN
  FOREACH r IN ARRAY ARRAY['app_ventas','app_puerta','analista_bi','operador_backup',
                           'rol_ventas','rol_puerta','rol_analitica','rol_backup'] LOOP
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
      EXECUTE format('DROP OWNED BY %I', r);
      EXECUTE format('DROP ROLE %I', r);
    END IF;
  END LOOP;
END $$;

-- Nadie fuera de los roles definidos puede conectarse ni crear objetos
REVOKE ALL ON DATABASE eventope FROM PUBLIC;
REVOKE ALL ON SCHEMA eventope FROM PUBLIC;

-- ---------------------------------------------------------------------
-- Integrante 1: ROMANI PARIONA, JIM MENLY  -> usuario app_ventas
-- ---------------------------------------------------------------------
CREATE ROLE rol_ventas NOLOGIN;
GRANT CONNECT ON DATABASE eventope TO rol_ventas;
GRANT USAGE ON SCHEMA eventope TO rol_ventas;
GRANT SELECT ON region, organizador_evento, recinto, evento_cultural, zona_entrada TO rol_ventas;
GRANT EXECUTE ON PROCEDURE sp_registrar_compra(BIGINT, INT, INT, VARCHAR, BIGINT) TO rol_ventas;
GRANT EXECUTE ON FUNCTION  fn_resumen_ventas_evento(INT) TO rol_ventas;

CREATE ROLE app_ventas LOGIN PASSWORD 'Ventas_2026' CONNECTION LIMIT 50;
ALTER ROLE app_ventas SET search_path = eventope, public;
GRANT rol_ventas TO app_ventas;

-- ---------------------------------------------------------------------
-- Integrante 2: GUTIERREZ MENDOZA, ANGIE CELESTE -> usuario app_puerta
-- ---------------------------------------------------------------------
CREATE ROLE rol_puerta NOLOGIN;
GRANT CONNECT ON DATABASE eventope TO rol_puerta;
GRANT USAGE ON SCHEMA eventope TO rol_puerta;
GRANT SELECT ON evento_cultural, zona_entrada TO rol_puerta;
GRANT SELECT (id_entrada, id_zona, estado) ON entrada_digital TO rol_puerta;
GRANT EXECUTE ON PROCEDURE sp_registrar_acceso(UUID, INT, VARCHAR, VARCHAR, BOOLEAN, VARCHAR) TO rol_puerta;

CREATE ROLE app_puerta LOGIN PASSWORD 'Puerta_2026' CONNECTION LIMIT 100;
ALTER ROLE app_puerta SET search_path = eventope, public;
GRANT rol_puerta TO app_puerta;

-- ---------------------------------------------------------------------
-- Integrante 3: PAICO LAZARO, SAMUEL JESUS -> usuario analista_bi
-- Solo lectura y SIN datos personales (fragmentacion vertical logica)
-- ---------------------------------------------------------------------
CREATE ROLE rol_analitica NOLOGIN;
GRANT CONNECT ON DATABASE eventope TO rol_analitica;
GRANT USAGE ON SCHEMA eventope TO rol_analitica;
GRANT SELECT ON region, organizador_evento, recinto, evento_cultural, zona_entrada,
                transaccion_compra, control_acceso_puerta TO rol_analitica;
-- columnas sin PII (se excluyen nombres, apellidos, documento, email y telefono)
GRANT SELECT (id_usuario, fecha_nacimiento, nse, id_region, fecha_registro) ON usuario TO rol_analitica;
GRANT EXECUTE ON FUNCTION fn_resumen_ventas_evento(INT) TO rol_analitica;

CREATE ROLE analista_bi LOGIN PASSWORD 'Analista_2026' CONNECTION LIMIT 5;
ALTER ROLE analista_bi SET search_path = eventope, public;
ALTER ROLE analista_bi SET default_transaction_read_only = on;
ALTER ROLE analista_bi SET statement_timeout = '60s';
GRANT rol_analitica TO analista_bi;

-- ---------------------------------------------------------------------
-- Integrante 4: CURI MAYTA, CARSON JOSE -> usuario operador_backup
-- Lectura total (pg_read_all_data) + REPLICATION para pg_dump / pg_basebackup
-- ---------------------------------------------------------------------
CREATE ROLE rol_backup NOLOGIN;
GRANT CONNECT ON DATABASE eventope TO rol_backup;
GRANT pg_read_all_data TO rol_backup;

CREATE ROLE operador_backup LOGIN REPLICATION PASSWORD 'Backup_2026' CONNECTION LIMIT 3;
GRANT rol_backup TO operador_backup;

-- ---------------------------------------------------------------------
-- Verificacion de roles y privilegios
-- ---------------------------------------------------------------------
SELECT r.rolname AS usuario, r.rolcanlogin AS login, r.rolreplication AS replicacion,
       r.rolconnlimit AS limite_conexiones,
       ARRAY(SELECT b.rolname FROM pg_auth_members m JOIN pg_roles b ON b.oid = m.roleid
              WHERE m.member = r.oid) AS roles_asignados
  FROM pg_roles r
 WHERE r.rolname IN ('app_ventas','app_puerta','analista_bi','operador_backup')
 ORDER BY 1;

SELECT grantee, table_name, string_agg(privilege_type, ', ' ORDER BY privilege_type) AS privilegios
  FROM information_schema.role_table_grants
 WHERE table_schema = 'eventope' AND grantee LIKE 'rol_%'
 GROUP BY grantee, table_name
 ORDER BY grantee, table_name;
