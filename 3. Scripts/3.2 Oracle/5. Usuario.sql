-- =====================================================================
-- EventoPe | Oracle 21c XE | 5. Usuario.sql
-- Perfil, roles y 1 usuario por integrante (privilegios minimos).
-- Ejecutar como SYS en la PDB despues de crear los objetos:
--   sqlplus sys/Admin_2026@//localhost:1521/XEPDB1 as sysdba @"5. Usuario.sql"
-- Contrasenas SOLO de laboratorio.
-- =====================================================================
SET ECHO ON
SET SQLBLANKLINES ON
SET DEFINE OFF
WHENEVER SQLERROR CONTINUE

-- Limpieza para re-ejecutar
DROP USER usr_etl_carga CASCADE;
DROP USER usr_liquidaciones CASCADE;
DROP USER usr_facturacion CASCADE;
DROP USER usr_tesoreria CASCADE;
DROP ROLE rol_etl_carga;
DROP ROLE rol_liquidaciones;
DROP ROLE rol_facturacion;
DROP ROLE rol_tesoreria;
DROP PROFILE perfil_finanzas CASCADE;

-- Perfil comun: bloqueo por intentos fallidos, caducidad y sesiones
CREATE PROFILE perfil_finanzas LIMIT
  FAILED_LOGIN_ATTEMPTS 5
  PASSWORD_LOCK_TIME    1/24
  PASSWORD_LIFE_TIME    90
  SESSIONS_PER_USER     3
  IDLE_TIME             30;

-- ---------------------------------------------------------------------
-- Integrante 1: ROMANI PARIONA, JIM MENLY -> USR_ETL_CARGA
-- Proceso ETL: solo carga ventas y eventos desde PostgreSQL
-- ---------------------------------------------------------------------
CREATE ROLE rol_etl_carga;
GRANT CREATE SESSION TO rol_etl_carga;
GRANT SELECT, INSERT ON eventope_fin.evento_fin         TO rol_etl_carga;
GRANT SELECT, INSERT ON eventope_fin.ventas_conciliadas TO rol_etl_carga;
GRANT SELECT         ON eventope_fin.organizador_fin    TO rol_etl_carga;

CREATE USER usr_etl_carga IDENTIFIED BY "Etl_Carga2026" PROFILE perfil_finanzas;
GRANT rol_etl_carga TO usr_etl_carga;

-- ---------------------------------------------------------------------
-- Integrante 2: GUTIERREZ MENDOZA, ANGIE CELESTE -> USR_LIQUIDACIONES
-- Analista de liquidaciones: genera liquidaciones, no factura ni paga
-- ---------------------------------------------------------------------
CREATE ROLE rol_liquidaciones;
GRANT CREATE SESSION TO rol_liquidaciones;
GRANT SELECT ON eventope_fin.plan_comision           TO rol_liquidaciones;
GRANT SELECT ON eventope_fin.evento_fin              TO rol_liquidaciones;
GRANT SELECT ON eventope_fin.ventas_conciliadas      TO rol_liquidaciones;
GRANT SELECT ON eventope_fin.devolucion_venta        TO rol_liquidaciones;
GRANT SELECT ON eventope_fin.liquidacion_organizador TO rol_liquidaciones;
GRANT EXECUTE ON eventope_fin.fn_calcular_comision   TO rol_liquidaciones;
GRANT EXECUTE ON eventope_fin.sp_generar_liquidacion TO rol_liquidaciones;

CREATE USER usr_liquidaciones IDENTIFIED BY "Liquida_2026" PROFILE perfil_finanzas;
GRANT rol_liquidaciones TO usr_liquidaciones;

-- ---------------------------------------------------------------------
-- Integrante 3: PAICO LAZARO, SAMUEL JESUS -> USR_FACTURACION
-- Facturacion electronica: emite comprobantes
-- ---------------------------------------------------------------------
CREATE ROLE rol_facturacion;
GRANT CREATE SESSION TO rol_facturacion;
GRANT SELECT ON eventope_fin.organizador_fin         TO rol_facturacion;
GRANT SELECT ON eventope_fin.liquidacion_organizador TO rol_facturacion;
GRANT SELECT ON eventope_fin.comprobante_electronico TO rol_facturacion;
GRANT EXECUTE ON eventope_fin.sp_emitir_comprobante  TO rol_facturacion;

CREATE USER usr_facturacion IDENTIFIED BY "Factura_2026" PROFILE perfil_finanzas;
GRANT rol_facturacion TO usr_facturacion;

-- ---------------------------------------------------------------------
-- Integrante 4: CURI MAYTA, CARSON JOSE -> USR_TESORERIA
-- Tesoreria: registra pagos; ve cuentas y liquidaciones
-- ---------------------------------------------------------------------
CREATE ROLE rol_tesoreria;
GRANT CREATE SESSION TO rol_tesoreria;
GRANT SELECT ON eventope_fin.cuenta_bancaria          TO rol_tesoreria;
GRANT SELECT ON eventope_fin.liquidacion_organizador  TO rol_tesoreria;
GRANT SELECT ON eventope_fin.pago_liquidacion         TO rol_tesoreria;
GRANT EXECUTE ON eventope_fin.sp_registrar_pago_liquidacion TO rol_tesoreria;

CREATE USER usr_tesoreria IDENTIFIED BY "Tesoreria_2026" PROFILE perfil_finanzas;
GRANT rol_tesoreria TO usr_tesoreria;

-- ---------------------------------------------------------------------
-- Verificacion
-- ---------------------------------------------------------------------
COLUMN username FORMAT A20
COLUMN profile  FORMAT A16
COLUMN granted_role FORMAT A20
SELECT username, account_status, profile FROM dba_users
 WHERE username LIKE 'USR_%' ORDER BY username;
SELECT grantee, granted_role FROM dba_role_privs
 WHERE grantee LIKE 'USR_%' ORDER BY grantee;
COLUMN grantee FORMAT A20
COLUMN table_name FORMAT A30
COLUMN privilege FORMAT A10
SELECT grantee, table_name, privilege FROM dba_tab_privs
 WHERE grantee LIKE 'ROL_%' ORDER BY grantee, table_name, privilege;
