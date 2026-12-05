-- =====================================================================
-- EventoPe | Cassandra 4.1 | 5. Usuarios.cql
-- Roles con permisos minimos + 1 usuario (rol con LOGIN) por integrante.
-- Ejecutar como superusuario cassandra. Contrasenas SOLO de laboratorio.
-- La prueba de inicio de sesion esta en "8. Pruebas_Indices.sh" (seccion usuarios).
-- =====================================================================

-- Limpieza para re-ejecutar
DROP ROLE IF EXISTS app_movil_cass;
DROP ROLE IF EXISTS app_puerta_cass;
DROP ROLE IF EXISTS analista_cass;
DROP ROLE IF EXISTS operador_backup_cass;
DROP ROLE IF EXISTS rol_app_movil;
DROP ROLE IF EXISTS rol_app_puerta;
DROP ROLE IF EXISTS rol_analista;
DROP ROLE IF EXISTS rol_backup;

-- ---------------------------------------------------------------------
-- DBA del proyecto. Buena practica: no usar el superusuario por defecto
-- "cassandra" (su login se valida con consistencia QUORUM y falla si un
-- datacenter esta caido; los demas roles usan LOCAL_ONE).
-- ---------------------------------------------------------------------
CREATE ROLE IF NOT EXISTS dba_eventope WITH PASSWORD = 'DbaCass_2026' AND SUPERUSER = true AND LOGIN = true;

-- ---------------------------------------------------------------------
-- Integrante 1: ROMANI PARIONA, JIM MENLY -> app_movil_cass
-- App del asistente: ve sus entradas y el token vigente del QR
-- ---------------------------------------------------------------------
CREATE ROLE rol_app_movil;
GRANT SELECT ON TABLE eventope_ks.entradas_por_usuario TO rol_app_movil;
GRANT SELECT ON TABLE eventope_ks.qr_token_activo      TO rol_app_movil;
GRANT MODIFY ON TABLE eventope_ks.qr_token_activo      TO rol_app_movil;
CREATE ROLE app_movil_cass WITH PASSWORD = 'Movil_2026' AND LOGIN = true;
GRANT rol_app_movil TO app_movil_cass;

-- ---------------------------------------------------------------------
-- Integrante 2: GUTIERREZ MENDOZA, ANGIE CELESTE -> app_puerta_cass
-- Tablets de puerta: escriben lecturas, contadores y alertas
-- ---------------------------------------------------------------------
CREATE ROLE rol_app_puerta;
GRANT MODIFY ON TABLE eventope_ks.lecturas_qr_por_evento    TO rol_app_puerta;
GRANT MODIFY ON TABLE eventope_ks.aforo_por_puerta          TO rol_app_puerta;
GRANT MODIFY ON TABLE eventope_ks.alertas_fraude_por_evento TO rol_app_puerta;
GRANT SELECT ON TABLE eventope_ks.qr_token_activo           TO rol_app_puerta;
CREATE ROLE app_puerta_cass WITH PASSWORD = 'PuertaCass_2026' AND LOGIN = true;
GRANT rol_app_puerta TO app_puerta_cass;

-- ---------------------------------------------------------------------
-- Integrante 3: PAICO LAZARO, SAMUEL JESUS -> analista_cass
-- Analitica: solo lectura del keyspace y ejecucion de UDF/UDA
-- ---------------------------------------------------------------------
CREATE ROLE rol_analista;
GRANT SELECT  ON KEYSPACE eventope_ks TO rol_analista;
GRANT EXECUTE ON ALL FUNCTIONS IN KEYSPACE eventope_ks TO rol_analista;
CREATE ROLE analista_cass WITH PASSWORD = 'AnalistaCass_2026' AND LOGIN = true;
GRANT rol_analista TO analista_cass;

-- ---------------------------------------------------------------------
-- Integrante 4: CURI MAYTA, CARSON JOSE -> operador_backup_cass
-- Respaldo logico (COPY TO) y consulta del esquema; sin escritura
-- ---------------------------------------------------------------------
CREATE ROLE rol_backup;
GRANT SELECT   ON KEYSPACE eventope_ks TO rol_backup;
GRANT DESCRIBE ON ALL ROLES TO rol_backup;
CREATE ROLE operador_backup_cass WITH PASSWORD = 'BackupCass_2026' AND LOGIN = true;
GRANT rol_backup TO operador_backup_cass;

-- Verificacion
LIST ROLES;
LIST ALL PERMISSIONS OF rol_app_movil;
LIST ALL PERMISSIONS OF rol_app_puerta;
LIST ALL PERMISSIONS OF rol_analista;
LIST ALL PERMISSIONS OF rol_backup;
