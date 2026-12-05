
CREATE KEYSPACE eventope_ks WITH replication = {'class': 'NetworkTopologyStrategy', 'dc_lima': '1', 'dc_regiones': '1'}  AND durable_writes = true;

CREATE FUNCTION eventope_ks.ff_latencia_promedio(state tuple<int, bigint>)
    CALLED ON NULL INPUT
    RETURNS double
    LANGUAGE java
    AS $$double r = 0; if (state.getInt(0) == 0) return null; r = state.getLong(1); r /= state.getInt(0); return Double.valueOf(r);$$;

CREATE FUNCTION eventope_ks.fn_es_rechazo(resultado text)
    RETURNS NULL ON NULL INPUT
    RETURNS int
    LANGUAGE java
    AS $$return resultado.equals("VALIDO") ? 0 : 1;$$;

CREATE FUNCTION eventope_ks.fn_precio_con_comision(precio decimal, pct decimal)
    RETURNS NULL ON NULL INPUT
    RETURNS decimal
    LANGUAGE java
    AS $$return precio.add(precio.multiply(pct).movePointLeft(2));$$;

CREATE FUNCTION eventope_ks.sf_contar_resultado(state map<text, int>, val text)
    CALLED ON NULL INPUT
    RETURNS map<text, int>
    LANGUAGE java
    AS $$if (val != null) { Integer c = (Integer) state.get(val); if (c == null) c = 1; else c++; state.put(val, c); } return state;$$;

CREATE FUNCTION eventope_ks.sf_latencia_acumular(state tuple<int, bigint>, val int)
    CALLED ON NULL INPUT
    RETURNS tuple<int, bigint>
    LANGUAGE java
    AS $$if (val != null) { state.setInt(0, state.getInt(0) + 1); state.setLong(1, state.getLong(1) + val.intValue()); } return state;$$;

CREATE AGGREGATE eventope_ks.uda_conteo_por_resultado(text)
    SFUNC sf_contar_resultado
    STYPE map<text, int>
    INITCOND {};

CREATE AGGREGATE eventope_ks.uda_latencia_promedio(int)
    SFUNC sf_latencia_acumular
    STYPE tuple<int, bigint>
    FINALFUNC ff_latencia_promedio
    INITCOND (0, 0);

CREATE TABLE eventope_ks.aforo_por_puerta (
    id_evento int,
    id_puerta text,
    ingresos counter,
    rechazos counter,
    PRIMARY KEY (id_evento, id_puerta)
) WITH CLUSTERING ORDER BY (id_puerta ASC)
    AND additional_write_policy = '99p'
    AND bloom_filter_fp_chance = 0.01
    AND caching = {'keys': 'ALL', 'rows_per_partition': 'NONE'}
    AND cdc = false
    AND comment = 'Contadores distribuidos de ingresos y rechazos'
    AND compaction = {'class': 'org.apache.cassandra.db.compaction.SizeTieredCompactionStrategy', 'max_threshold': '32', 'min_threshold': '4'}
    AND compression = {'chunk_length_in_kb': '16', 'class': 'org.apache.cassandra.io.compress.LZ4Compressor'}
    AND memtable = 'default'
    AND crc_check_chance = 1.0
    AND default_time_to_live = 0
    AND extensions = {}
    AND gc_grace_seconds = 864000
    AND max_index_interval = 2048
    AND memtable_flush_period_in_ms = 0
    AND min_index_interval = 128
    AND read_repair = 'BLOCKING'
    AND speculative_retry = '99p';

CREATE TABLE eventope_ks.alertas_fraude_por_evento (
    id_evento int,
    fecha_hora timestamp,
    id_entrada text,
    id_dispositivo text,
    id_puerta text,
    motivo text,
    severidad int,
    PRIMARY KEY (id_evento, fecha_hora, id_entrada)
) WITH CLUSTERING ORDER BY (fecha_hora DESC, id_entrada ASC)
    AND additional_write_policy = '99p'
    AND bloom_filter_fp_chance = 0.01
    AND caching = {'keys': 'ALL', 'rows_per_partition': 'NONE'}
    AND cdc = false
    AND comment = 'Intentos sospechosos (duplicados, QR vencido, clonacion)'
    AND compaction = {'class': 'org.apache.cassandra.db.compaction.SizeTieredCompactionStrategy', 'max_threshold': '32', 'min_threshold': '4'}
    AND compression = {'chunk_length_in_kb': '16', 'class': 'org.apache.cassandra.io.compress.LZ4Compressor'}
    AND memtable = 'default'
    AND crc_check_chance = 1.0
    AND default_time_to_live = 0
    AND extensions = {}
    AND gc_grace_seconds = 864000
    AND max_index_interval = 2048
    AND memtable_flush_period_in_ms = 0
    AND min_index_interval = 128
    AND read_repair = 'BLOCKING'
    AND speculative_retry = '99p';

CREATE INDEX idx_alerta_motivo ON eventope_ks.alertas_fraude_por_evento (motivo);

CREATE TABLE eventope_ks.entradas_por_usuario (
    id_usuario bigint,
    fecha_compra timestamp,
    id_entrada uuid,
    codigo_serie text,
    estado text,
    id_evento int,
    nombre_evento text,
    precio decimal,
    zona text,
    PRIMARY KEY (id_usuario, fecha_compra, id_entrada)
) WITH CLUSTERING ORDER BY (fecha_compra DESC, id_entrada ASC)
    AND additional_write_policy = '99p'
    AND bloom_filter_fp_chance = 0.01
    AND caching = {'keys': 'ALL', 'rows_per_partition': 'NONE'}
    AND cdc = false
    AND comment = 'Entradas de cada asistente (lectura desde la app movil)'
    AND compaction = {'class': 'org.apache.cassandra.db.compaction.SizeTieredCompactionStrategy', 'max_threshold': '32', 'min_threshold': '4'}
    AND compression = {'chunk_length_in_kb': '16', 'class': 'org.apache.cassandra.io.compress.LZ4Compressor'}
    AND memtable = 'default'
    AND crc_check_chance = 1.0
    AND default_time_to_live = 0
    AND extensions = {}
    AND gc_grace_seconds = 864000
    AND max_index_interval = 2048
    AND memtable_flush_period_in_ms = 0
    AND min_index_interval = 128
    AND read_repair = 'BLOCKING'
    AND speculative_retry = '99p';

CREATE INDEX idx_entrada_estado ON eventope_ks.entradas_por_usuario (estado);

CREATE TABLE eventope_ks.lecturas_qr_por_evento (
    id_evento int,
    fecha date,
    fecha_hora timestamp,
    id_lectura timeuuid,
    id_dispositivo text,
    id_entrada text,
    id_puerta text,
    latencia_ms int,
    resultado text,
    PRIMARY KEY ((id_evento, fecha), fecha_hora, id_lectura)
) WITH CLUSTERING ORDER BY (fecha_hora DESC, id_lectura ASC)
    AND additional_write_policy = '99p'
    AND bloom_filter_fp_chance = 0.01
    AND caching = {'keys': 'ALL', 'rows_per_partition': 'NONE'}
    AND cdc = false
    AND comment = 'Lecturas de QR en puerta por evento y dia (alta escritura)'
    AND compaction = {'class': 'org.apache.cassandra.db.compaction.SizeTieredCompactionStrategy', 'max_threshold': '32', 'min_threshold': '4'}
    AND compression = {'chunk_length_in_kb': '16', 'class': 'org.apache.cassandra.io.compress.LZ4Compressor'}
    AND memtable = 'default'
    AND crc_check_chance = 1.0
    AND default_time_to_live = 0
    AND extensions = {}
    AND gc_grace_seconds = 864000
    AND max_index_interval = 2048
    AND memtable_flush_period_in_ms = 0
    AND min_index_interval = 128
    AND read_repair = 'BLOCKING'
    AND speculative_retry = '99p';

CREATE INDEX idx_lectura_dispositivo ON eventope_ks.lecturas_qr_por_evento (id_dispositivo);

CREATE INDEX idx_lectura_resultado ON eventope_ks.lecturas_qr_por_evento (resultado);

CREATE TABLE eventope_ks.qr_token_activo (
    id_entrada uuid PRIMARY KEY,
    generado timestamp,
    id_evento int,
    token_qr text,
    version_clave int
) WITH additional_write_policy = '99p'
    AND bloom_filter_fp_chance = 0.01
    AND caching = {'keys': 'ALL', 'rows_per_partition': 'NONE'}
    AND cdc = false
    AND comment = 'Token rotativo del QR; caduca automaticamente por TTL'
    AND compaction = {'class': 'org.apache.cassandra.db.compaction.SizeTieredCompactionStrategy', 'max_threshold': '32', 'min_threshold': '4'}
    AND compression = {'chunk_length_in_kb': '16', 'class': 'org.apache.cassandra.io.compress.LZ4Compressor'}
    AND memtable = 'default'
    AND crc_check_chance = 1.0
    AND default_time_to_live = 30
    AND extensions = {}
    AND gc_grace_seconds = 864000
    AND max_index_interval = 2048
    AND memtable_flush_period_in_ms = 0
    AND min_index_interval = 128
    AND read_repair = 'BLOCKING'
    AND speculative_retry = '99p';
