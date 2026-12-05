-- =====================================================================
-- EventoPe | Cassandra 4.1 | 4. Funciones_UDF_UDA.cql
-- Cassandra no tiene procedimientos almacenados: se usan funciones
-- definidas por el usuario (UDF) y agregaciones (UDA) en Java.
-- Requiere user_defined_functions_enabled: true (ver docker-compose.yml).
-- =====================================================================
USE eventope_ks;

-- ---------------------------------------------------------------------
-- Integrante 1: ROMANI PARIONA, JIM MENLY
-- UDF fn_precio_con_comision: precio + comision (porcentaje 3 a 5)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_precio_con_comision (precio decimal, pct decimal)
  RETURNS NULL ON NULL INPUT
  RETURNS decimal
  LANGUAGE java
  AS 'return precio.add(precio.multiply(pct).movePointLeft(2));';

-- ---------------------------------------------------------------------
-- Integrante 2: GUTIERREZ MENDOZA, ANGIE CELESTE
-- UDA uda_latencia_promedio: promedio de latencia de lectura (ms)
-- estado = (cantidad, suma)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION sf_latencia_acumular (state tuple<int, bigint>, val int)
  CALLED ON NULL INPUT
  RETURNS tuple<int, bigint>
  LANGUAGE java
  AS 'if (val != null) { state.setInt(0, state.getInt(0) + 1); state.setLong(1, state.getLong(1) + val.intValue()); } return state;';

CREATE OR REPLACE FUNCTION ff_latencia_promedio (state tuple<int, bigint>)
  CALLED ON NULL INPUT
  RETURNS double
  LANGUAGE java
  AS 'double r = 0; if (state.getInt(0) == 0) return null; r = state.getLong(1); r /= state.getInt(0); return Double.valueOf(r);';

CREATE OR REPLACE AGGREGATE uda_latencia_promedio (int)
  SFUNC sf_latencia_acumular
  STYPE tuple<int, bigint>
  FINALFUNC ff_latencia_promedio
  INITCOND (0, 0);

-- ---------------------------------------------------------------------
-- Integrante 3: PAICO LAZARO, SAMUEL JESUS
-- UDF fn_es_rechazo: 1 si la lectura fue rechazada, 0 si fue valida
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_es_rechazo (resultado text)
  RETURNS NULL ON NULL INPUT
  RETURNS int
  LANGUAGE java
  AS 'return resultado.equals("VALIDO") ? 0 : 1;';

-- ---------------------------------------------------------------------
-- Integrante 4: CURI MAYTA, CARSON JOSE
-- UDA uda_conteo_por_resultado: mapa {resultado: cantidad} (GROUP BY en una sola pasada)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION sf_contar_resultado (state map<text, int>, val text)
  CALLED ON NULL INPUT
  RETURNS map<text, int>
  LANGUAGE java
  AS 'if (val != null) { Integer c = (Integer) state.get(val); if (c == null) c = 1; else c++; state.put(val, c); } return state;';

CREATE OR REPLACE AGGREGATE uda_conteo_por_resultado (text)
  SFUNC sf_contar_resultado
  STYPE map<text, int>
  INITCOND {};

SELECT function_name, argument_types, return_type, language
  FROM system_schema.functions WHERE keyspace_name = 'eventope_ks';
SELECT aggregate_name, argument_types, state_type, final_func
  FROM system_schema.aggregates WHERE keyspace_name = 'eventope_ks';
