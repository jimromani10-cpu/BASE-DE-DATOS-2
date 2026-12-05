-- =====================================================================
-- Proyecto : EventoPe - Boletaje digital y anti-reventa
-- Curso    : Base de Datos II - UTP 2026
-- Motor    : Apache Cassandra 4.1 (cass1 dc_lima, cass2 dc_regiones)
-- Archivo  : 1. Keyspace.cql
-- Ejecutar : cqlsh cass1 -u cassandra -p cassandra -f "1. Keyspace.cql"
-- Nombres solo en ASCII (sin tildes ni enies).
-- =====================================================================

-- Las credenciales y permisos tambien se replican en ambos datacenters
ALTER KEYSPACE system_auth
  WITH replication = {'class': 'NetworkTopologyStrategy', 'dc_lima': 1, 'dc_regiones': 1};

DROP KEYSPACE IF EXISTS eventope_ks;

-- Una replica por datacenter: cada DC tiene la copia completa y la
-- replicacion entre DCs es ASINCRONICA (consistencia eventual)
CREATE KEYSPACE eventope_ks
  WITH replication = {'class': 'NetworkTopologyStrategy', 'dc_lima': 1, 'dc_regiones': 1}
  AND durable_writes = true;

DESCRIBE KEYSPACE eventope_ks;
