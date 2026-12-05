-- =====================================================================
-- Proyecto : EventoPe - Boletaje digital y anti-reventa
-- Curso    : Base de Datos II - UTP 2026
-- Motor    : Oracle Database 21c XE (contenedor oracle-xe, PDB XEPDB1)
-- Archivo  : 1. Base_datos.sql
-- Ejecutar como SYS en la PDB:
--   sqlplus sys/Admin_2026@//localhost:1521/XEPDB1 as sysdba @"1. Base_datos.sql"
-- Crea tablespaces (uno por grupo de fragmentos), el esquema dueno
-- EVENTOPE_FIN y el directorio de Data Pump.
-- Nombres de objetos solo en ASCII (sin tildes ni enies).
-- =====================================================================
SET ECHO ON
SET SQLBLANKLINES ON
SET DEFINE OFF
WHENEVER SQLERROR CONTINUE

SHOW CON_NAME

-- Limpieza (los errores ORA-01918 / ORA-00959 se ignoran en la primera ejecucion)
DROP USER eventope_restore CASCADE;
DROP USER eventope_fin CASCADE;
DROP TABLESPACE ts_eventope_data     INCLUDING CONTENTS AND DATAFILES;
DROP TABLESPACE ts_eventope_lima     INCLUDING CONTENTS AND DATAFILES;
DROP TABLESPACE ts_eventope_regiones INCLUDING CONTENTS AND DATAFILES;

WHENEVER SQLERROR EXIT FAILURE

-- Tablespace general del esquema
CREATE TABLESPACE ts_eventope_data
  DATAFILE '/opt/oracle/oradata/XE/XEPDB1/ts_eventope_data01.dbf'
  SIZE 200M REUSE AUTOEXTEND ON NEXT 50M MAXSIZE 3G;

-- Tablespaces para ubicar los fragmentos de ventas_conciliadas
CREATE TABLESPACE ts_eventope_lima
  DATAFILE '/opt/oracle/oradata/XE/XEPDB1/ts_eventope_lima01.dbf'
  SIZE 50M REUSE AUTOEXTEND ON NEXT 25M MAXSIZE 1G;

CREATE TABLESPACE ts_eventope_regiones
  DATAFILE '/opt/oracle/oradata/XE/XEPDB1/ts_eventope_regiones01.dbf'
  SIZE 50M REUSE AUTOEXTEND ON NEXT 25M MAXSIZE 1G;

-- Esquema dueno de los objetos
CREATE USER eventope_fin IDENTIFIED BY "EventoPe_Fin2026"
  DEFAULT TABLESPACE ts_eventope_data
  TEMPORARY TABLESPACE temp
  QUOTA UNLIMITED ON ts_eventope_data
  QUOTA UNLIMITED ON ts_eventope_lima
  QUOTA UNLIMITED ON ts_eventope_regiones;

GRANT CREATE SESSION, CREATE TABLE, CREATE SEQUENCE, CREATE PROCEDURE,
      CREATE VIEW, CREATE TRIGGER TO eventope_fin;

-- Privilegios para SET AUTOTRACE ON y DBMS_XPLAN (evidencia de indices)
GRANT SELECT_CATALOG_ROLE TO eventope_fin;
GRANT SELECT ON sys.v_$session                  TO eventope_fin;
GRANT SELECT ON sys.v_$sesstat                  TO eventope_fin;
GRANT SELECT ON sys.v_$statname                 TO eventope_fin;
GRANT SELECT ON sys.v_$mystat                   TO eventope_fin;
GRANT SELECT ON sys.v_$sql                      TO eventope_fin;
GRANT SELECT ON sys.v_$sql_plan                 TO eventope_fin;
GRANT SELECT ON sys.v_$sql_plan_statistics_all  TO eventope_fin;

-- Directorio para Data Pump (expdp / impdp)
CREATE OR REPLACE DIRECTORY dp_backup AS '/opt/oracle/backup/datapump';
GRANT READ, WRITE ON DIRECTORY dp_backup TO eventope_fin;

-- Verificacion
SELECT tablespace_name, status, contents FROM dba_tablespaces
 WHERE tablespace_name LIKE 'TS_EVENTOPE%' ORDER BY 1;
SELECT username, default_tablespace, account_status FROM dba_users
 WHERE username = 'EVENTOPE_FIN';
