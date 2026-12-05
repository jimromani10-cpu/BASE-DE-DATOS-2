-- =====================================================================
-- Proyecto : EventoPe - Boletaje digital y anti-reventa
-- Curso    : Base de Datos II - UTP 2026
-- Motor    : PostgreSQL 16  (contenedor pg-primary)
-- Archivo  : 1. Base_datos.sql
-- Ejecutar : psql -U postgres -d postgres -f "1. Base_datos.sql"
-- Nota     : todos los nombres de objetos usan ASCII (sin tildes ni enies)
--            para que los scripts sean reproducibles en cualquier cliente.
-- =====================================================================
\set ON_ERROR_STOP on

DROP DATABASE IF EXISTS eventope WITH (FORCE);
CREATE DATABASE eventope
  WITH ENCODING 'UTF8'
       TEMPLATE template0;

COMMENT ON DATABASE eventope IS 'EventoPe - nucleo transaccional OLTP (ventas, QR y control de acceso)';

\connect eventope

CREATE SCHEMA IF NOT EXISTS eventope AUTHORIZATION postgres;
COMMENT ON SCHEMA eventope IS 'Esquema principal de EventoPe';

-- pgcrypto: gen_random_bytes() para las semillas de los QR dinamicos
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA public;
-- postgres_fdw: fragmentos remotos (ver carpeta Fragmentacion)
CREATE EXTENSION IF NOT EXISTS postgres_fdw WITH SCHEMA public;

ALTER DATABASE eventope SET search_path TO eventope, public;
ALTER DATABASE eventope SET timezone TO 'America/Lima';

SELECT current_database() AS base_creada, version() AS version_motor;
