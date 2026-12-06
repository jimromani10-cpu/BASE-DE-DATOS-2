# EventoPe – Guía para la demostración al docente

Todos los datos son ficticios. Las contraseñas son solo de laboratorio y están en el README.

## 0. Antes de empezar (5 minutos antes)

1. Abre **Docker Desktop** y espera a que diga *Engine running*.
2. En PowerShell, dentro de la carpeta `BASE DE DATOS 2`:
   ```powershell
   powershell -ExecutionPolicy Bypass -File ".\3. Scripts\Iniciar_Demo.ps1"
   ```
3. Abre **DBeaver** (PostgreSQL y Oracle), **MongoDB Compass** (MongoDB) y una ventana de PowerShell (Cassandra).

## 1. Dónde está el código (lo que el profesor quiere ver)

Todo está en `3. Scripts`, numerado en el orden en que se ejecuta:

| Motor | Carpeta | Archivos |
|---|---|---|
| PostgreSQL | `3.1 Postgresql` | 1 Base de datos · 2 Tablas · 3 Índices · 4 Procedimientos/funciones · 5 Usuarios · 6 Data · 7 Backups/Restore · 8 Pruebas · 9 Replicación · `Fragmentacion\Scripts` |
| Oracle | `3.2 Oracle` | mismos 8 pasos + `Fragmentacion\Scripts\1. Fragmentacion_Oracle.sql` |
| MongoDB | `3.3 MongoDB` | `Scripts` 1–8 (colecciones, índices, funciones, usuarios, data, consultas, backups, pruebas) · `Replicacion` · `Fragmentacion` (sharding) |
| Cassandra | `3.4 Cassandra` | `Scripts` 1–9 (keyspace, tablas, índices, UDF/UDA, usuarios, data, consultas, pruebas, backups) · `Replicacion` · `Fragmentacion` |
| Hadoop | `3.5 Hadoop` | exportación, carga a HDFS, `mapper.sh` y `reducer.sh` (MapReduce) |
| ETL | `3.6 Integracion_ETL` | `etl_pg_to_oracle.py` (PostgreSQL → Oracle) |

Los resultados de cada ejecución (logs) están en `5. Evidencias`.

Para mostrar un script: en DBeaver, **File → Open File…**, elige el `.sql` y se abre con colores. Para `.js` y `.cql` puedes abrirlos con VS Code o el Bloc de notas.

## 2. PostgreSQL (DBeaver → "EventoPe - PostgreSQL primario")

Clic derecho en la conexión → **SQL Editor → New SQL script**, pega y ejecuta con **Ctrl+Enter**:

```sql
-- Tablas del modelo
SELECT table_schema, table_name FROM information_schema.tables
WHERE table_schema IN ('eventope','distribuida') ORDER BY 1,2;

-- Fragmentación horizontal: cuántas filas hay en cada fragmento por región
SELECT tableoid::regclass AS fragmento, count(*)
FROM eventope.transaccion_compra GROUP BY 1 ORDER BY 1;

-- Índices: tiempo ANTES / DESPUÉS / % de mejora (uno por integrante)
SELECT * FROM eventope.demo_indice_resultado;

-- Plan de ejecución usando un índice
EXPLAIN ANALYZE SELECT * FROM eventope.usuario
WHERE lower(email) = 'asistente1@correo.eventope.test';

-- Función del proyecto
SELECT * FROM eventope.fn_resumen_ventas_evento(1);

-- Usuarios y roles
SELECT rolname FROM pg_roles WHERE rolname !~ '^pg_' ORDER BY 1;

-- Replicación asíncrona (debe decir streaming | async)
SELECT client_addr, state, sync_state FROM pg_stat_replication;
```

En la conexión **"EventoPe - PostgreSQL replica"** ejecuta `SELECT count(*) FROM eventope.usuario;` y verás el mismo número que en el primario (la réplica es solo de lectura).

## 3. Oracle (DBeaver → "EventoPe - Oracle XE (eventope_fin)")

```sql
-- 10 tablas (mínimo pedido: 7)
SELECT table_name, num_rows FROM user_tables ORDER BY 1;

-- Fragmentación (particiones por región)
SELECT table_name, partition_name, num_rows FROM user_tab_partitions
WHERE table_name = 'VENTAS_CONCILIADAS' ORDER BY 2;

-- Índices ANTES / DESPUÉS / mejora
SELECT * FROM demo_indice_resultado;

-- Procedimientos y funciones
SELECT object_name, object_type FROM user_objects
WHERE object_type IN ('PROCEDURE','FUNCTION') ORDER BY 2,1;

-- Usuarios creados
SELECT username FROM all_users WHERE username LIKE 'USR%' OR username LIKE 'EVENTOPE%';
```

## 4. MongoDB (Compass)

1. **Add new connection** → pega:
   `mongodb://admin:Admin_2026@localhost:27017/?authSource=admin&directConnection=true` → **Connect**.
2. Abre la base **eventope_nosql**: verás 5 colecciones + 2 vistas.
3. En **eventos_catalogo**, en *Filter* escribe `{ "categoria": "CONCIERTO" }` → **Find** (10 082 documentos).
4. Pestaña **Indexes**: muestra los índices creados. Pestaña **Explain**: muestra que la consulta usa el índice (IXSCAN).
5. Colección **demo_indice_resultado**: tiempos antes/después por integrante.
6. Abajo, **>_MONGOSH**: escribe `rs.status().members.map(m => m.name + ' ' + m.stateStr)` → réplica con 1 PRIMARY y 2 SECONDARY.

## 5. Cassandra (PowerShell)

```powershell
docker exec -it cass1 cqlsh -u dba_eventope -p DbaCass_2026
```

Dentro de cqlsh:

```sql
USE eventope_ks;
DESCRIBE TABLES;
SELECT * FROM entradas_por_usuario WHERE id_usuario = 104937;
SELECT * FROM aforo_por_puerta WHERE id_evento = 23;
SELECT keyspace_name, replication FROM system_schema.keyspaces WHERE keyspace_name = 'eventope_ks';
EXIT;
```

La última consulta muestra la replicación en 2 datacenters (`dc_lima` y `dc_regiones`). Para ver los dos nodos:

```powershell
docker exec cass1 nodetool status
```

## 6. Hadoop (navegador)

- **http://localhost:9870** → *Utilities → Browse the file system* → carpeta `/datalake`: datos exportados de las 4 bases.
- **http://localhost:8088** → los 2 trabajos MapReduce con estado **SUCCEEDED**.

## 7. Si algo falla

- *Connection refused*: Docker Desktop no está abierto o falta correr `Iniciar_Demo.ps1`.
- Oracle tarda unos 2 minutos en aceptar conexiones después de encenderse.
- DBeaver pide descargar un *driver* la primera vez: pulsa **Download**.
