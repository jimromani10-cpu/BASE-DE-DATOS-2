# EventoPe – Arquitectura de datos distribuida para boletaje digital y anti-reventa

**Curso:** Base de Datos II – Universidad Tecnológica del Perú (Lima, 2026)
**Proyecto final**

| N.º | Integrante (Apellidos, Nombres) |
|---|---|
| 1 | ROMANI PARIONA, JIM MENLY |
| 2 | GUTIERREZ MENDOZA, ANGIE CELESTE |
| 3 | PAICO LAZARO, SAMUEL JESUS |
| 4 | CURI MAYTA, CARSON JOSE |

**Docente:** BUSTAMANTE ROMERO, JOSE

## ENTREGA FINAL PARA EVALUACIÓN

La entrega empaquetada está en la carpeta **[`0. ENTREGA_FINAL`](0.%20ENTREGA_FINAL)**:

| Archivo | Tamaño aprox. | Contenido |
|---|---|---|
| `EventoPe_BD2_Entregable_Final.zip` | ~55 MB | Entrega completa: informe, anexos, scripts, diagramas, respaldos y evidencias |
| `EventoPe_BD2_Entregable_Ligero.zip` | < 30 MB | Misma entrega sin los archivos de respaldo pesados (`.dump`, `.archive.gz`), para subir a la plataforma del curso |

| Criterio de la rúbrica | Ubicación |
|---|---|
| Informe final (Word y PDF) | `1. Informe_Base_Datos.docx` / `1. Informe_Base_Datos.pdf` |
| Project Charter y cronograma | `2. Anexos/2.1 Project_Charter.docx` |
| Diccionario de datos | `2. Anexos/2.2 Diccionario_datos.xlsx` |
| Diagrama de arquitectura (Docker, sin AWS) | `3. Scripts/DiagramaArquitectura.jpg` |
| Esquema de fragmentación | `3. Scripts/DiagramaFragmentacion.jpg` |
| Diagramas lógicos (PostgreSQL, Oracle, MongoDB, Cassandra) | `3. Scripts/3.1 … 3.4/DiagramaLogico.jpg` |
| Scripts SQL / NoSQL, fragmentación, replicación, Hadoop y ETL | `3. Scripts/` |
| Respaldos y restauración | `4. Backups/` y `5. Evidencias/*/07_*`, `09_*` |
| Evidencias de ejecución (índices ANTES/DESPUÉS, usuarios, réplicas) | `5. Evidencias/` |
> **Todos los datos de prueba son FICTICIOS**: DNI `9000xxxx`, correos `@correo.eventope.test`,
> teléfonos `900xxxxxx`, RUC `2099900xxxx`, CCI `0029990000…`. No corresponden a personas ni empresas reales.

---

## 1. Estructura del repositorio

```
BASE DE DATOS 2/
├── 1. Informe_Base_Datos.docx        (y su versión PDF)
├── 2. Anexos/
│   ├── 2.1 Project_Charter.docx
│   └── 2.2 Diccionario_datos.xlsx
├── 3. Scripts/
│   ├── 3.1 Postgresql/   1..9 *.sql, Fragmentacion/Scripts, docker/, DiagramaLogico.jpg
│   ├── 3.2 Oracle/       1..8 *.sql, Fragmentacion/Scripts, rman/, docker/, DiagramaLogico.jpg
│   ├── 3.3 MongoDB/      Scripts/ (1..8), Replicacion/Scripts, Fragmentacion/Scripts, DiagramaLogico.jpg
│   ├── 3.4 Cassandra/    Scripts/ (1..9), Replicacion/Scripts, Fragmentacion/Scripts, docker/, DiagramaLogico.jpg
│   ├── 3.5 Hadoop/       docker/, Scripts/ (exportación, HDFS, MapReduce)
│   ├── 3.6 Integracion_ETL/  ETL PostgreSQL -> Oracle (Python en contenedor)
│   ├── Ejecutar_1_PostgreSQL.ps1 … Ejecutar_5_Hadoop_ETL.ps1, _comun.ps1
├── 4. Backups/        respaldos generados (dump, Data Pump, mongodump, snapshots, CSV)
└── 5. Evidencias/     salida completa de cada script (logs para el informe)
```

Todos los nombres de objetos (tablas, columnas, índices, usuarios) están en **ASCII, sin tildes, sin ñ y sin espacios**, para que los scripts sean reproducibles.

## 2. Requisitos

* Windows 10/11 con **Docker Desktop** (WSL2) y al menos **12 GB de RAM** asignables a Docker.
* Windows PowerShell 5.1 (incluido en Windows). No se necesita instalar PostgreSQL, Oracle, MongoDB, Cassandra, Hadoop ni Python: todo corre en contenedores.
* Si PowerShell bloquea los scripts: `powershell -ExecutionPolicy Bypass -File .\Ejecutar_1_PostgreSQL.ps1`

## 3. Ejecución (orden)

Desde la carpeta `3. Scripts`:

| Paso | Script | Qué hace | Tiempo aprox. |
|---|---|---|---|
| 1 | `Ejecutar_1_PostgreSQL.ps1` | Primario + 2 réplicas asíncronas + 2 nodos de fragmentos; scripts 1→6, 8, 9, fragmentación (local y distribuida con postgres_fdw), backup y restauración | 10–15 min |
| 2 | `Ejecutar_2_Oracle.ps1` | Oracle 21c XE; scripts 1→6, 8 (AUTOTRACE), fragmentación, RMAN nivel 0/1 + validación, Data Pump + restauración | 20–30 min (1.ª vez) |
| 3 | `Ejecutar_3_MongoDB.ps1` | Replica set rs0 (3 nodos) + scripts 1→8 + cluster fragmentado por zonas | 5–10 min |
| 4 | `Ejecutar_4_Cassandra.ps1` | 2 nodos / 2 datacenters; scripts 1→9, TRACING, snapshot + restauración, caída de un DC | 10–15 min |
| 5 | `Ejecutar_5_Hadoop_ETL.ps1` | ETL PostgreSQL→Oracle, exportación de las 4 bases, Data Lake HDFS y MapReduce | 5–10 min |

Cada paso guarda la salida completa en `5. Evidencias\<motor>\NN_<script>.log` y al final imprime el **resumen ANTES / DESPUÉS / MEJORA %** de los índices para copiarlo al informe.
Para ahorrar memoria, se puede apagar un entorno con `docker compose -f "<ruta>\docker-compose.yml" stop` cuando ya se tienen sus evidencias (el paso 5 necesita encendidos pg-primary, pg-replica2, oracle-xe, mongo1..3 y cass1..2).

## 4. Credenciales (SOLO laboratorio)

| Motor | Usuario | Contraseña | Uso |
|---|---|---|---|
| PostgreSQL | postgres | Admin_2026 | administrador |
| PostgreSQL | replicator | Repl_2026 | replicación / pg_basebackup |
| PostgreSQL | app_ventas / app_puerta / analista_bi / operador_backup | Ventas_2026 / Puerta_2026 / Analista_2026 / Backup_2026 | integrantes 1–4 |
| Oracle | sys, system | Admin_2026 | administrador |
| Oracle | eventope_fin | EventoPe_Fin2026 | dueño del esquema |
| Oracle | usr_etl_carga / usr_liquidaciones / usr_facturacion / usr_tesoreria | Etl_Carga2026 / Liquida_2026 / Factura_2026 / Tesoreria_2026 | integrantes 1–4 |
| MongoDB | admin | Admin_2026 | root |
| MongoDB | app_catalogo / app_resenas / app_puerta_nosql / analista_nosql | Catalogo_2026 / Resenas_2026 / PuertaNoSQL_2026 / Analista_2026 | integrantes 1–4 |
| Cassandra | cassandra / dba_eventope | cassandra / DbaCass_2026 | superusuarios |
| Cassandra | app_movil_cass / app_puerta_cass / analista_cass / operador_backup_cass | Movil_2026 / PuertaCass_2026 / AnalistaCass_2026 / BackupCass_2026 | integrantes 1–4 |

Puertos: PostgreSQL 5432 (primario), 5433–5434 (réplicas), 5435–5436 (fragmentos); Oracle 1521; MongoDB 27017–27019 (rs0), 27030 (mongos); Cassandra 9042–9043; HDFS 9870; YARN 8088.

## 5. Lista de evidencias para el informe

| Observación del docente | Evidencia (archivo de `5. Evidencias`) |
|---|---|
| Índices sin tiempos ANTES/DESPUÉS | `1_PostgreSQL/08_*.log` (EXPLAIN ANALYZE, BUFFERS), `2_Oracle/08_*.log` (SET AUTOTRACE ON), `3_MongoDB/08_*.log` (explain executionStats), `4_Cassandra/08_*.log` (TRACING) |
| Sin evidencia de backups | `1_PostgreSQL/07_*.log` (pg_dump, pg_basebackup), `2_Oracle/07_*.log` (RMAN, expdp), `3_MongoDB/07_*.log` (mongodump), `4_Cassandra/09_*.log` (snapshot, COPY TO) |
| Sin prueba de restauración | mismos logs: restauración en `eventope_restore` / `EVENTOPE_RESTORE` / `nodetool import` + comparación de conteos |
| Oracle con menos de 7 tablas | `2_Oracle/02_Tablas.log` (9 tablas) |
| Fragmentación aplicada | `1_PostgreSQL/F1..F3`, `2_Oracle/F1`, `3_MongoDB/F1..F2`, `4_Cassandra/F1` |
| Replicación asíncrona | `1_PostgreSQL/09_*.log`, `3_MongoDB/R2_*.log`, `4_Cassandra/R1_*.log` |
| Usuarios (inicio de sesión y permisos) | `*/08_*.log` (PostgreSQL, Oracle, Cassandra) y `3_MongoDB/04_*.log` |
| Consultas NoSQL de negocio | `3_MongoDB/06_*.log`, `4_Cassandra/07_*.log` |
| Integración Big Data | `5_Hadoop_ETL/*.log` + capturas de http://localhost:9870 y http://localhost:8088 |

## 6. Responsables por objeto

| Integrante | PostgreSQL | Oracle | MongoDB | Cassandra |
|---|---|---|---|---|
| 1. Romani Pariona | `sp_registrar_compra`, `idx_evento_publicado_fecha`, `app_ventas` | `fn_calcular_comision`, `idx_liq_org_estado`, `usr_etl_carga` | `registrarResena`, `idx_evento_categoria_fecha`, `app_catalogo` | `fn_precio_con_comision`, `idx_entrada_estado`, `app_movil_cass` |
| 2. Gutierrez Mendoza | `fn_resumen_ventas_evento`, `idx_trx_usuario_fecha`, `app_puerta` | `sp_generar_liquidacion`, `idx_orgfin_razon_upper`, `usr_liquidaciones` | `recomendarEventos`, `idx_resena_evento_fecha`, `app_resenas` | `uda_latencia_promedio`, `idx_lectura_resultado`, `app_puerta_cass` |
| 3. Paico Lazaro | `sp_registrar_acceso`, `idx_acceso_evento_resultado`, `analista_bi` | `sp_emitir_comprobante`, `idx_comp_org_fecha`, `usr_facturacion` | `registrarLecturaPuerta`, `idx_tele_evento_resultado_fecha`, `app_puerta_nosql` | `fn_es_rechazo`, `idx_alerta_motivo`, `analista_cass` |
| 4. Curi Mayta | `sp_anular_compra`, `idx_usuario_email_lower`, `operador_backup` | `sp_registrar_pago_liquidacion`, `idx_ventas_evento_liq`, `usr_tesoreria` | `reporteAforoEvento`, `idx_perfil_historial_evento`, `analista_nosql` | `uda_conteo_por_resultado`, `idx_lectura_dispositivo`, `operador_backup_cass` |

Cada integrante carga 100 registros en las tablas/colecciones principales (400 en total; comentarios "Integrante N" en los scripts `6. Data`).

## 7. Repositorio GitHub

Repositorio público: https://github.com/jimromani10-cpu/BASE-DE-DATOS-2

Para clonarlo:

```powershell
git clone https://github.com/jimromani10-cpu/BASE-DE-DATOS-2.git
```

Los respaldos grandes (piezas RMAN, `base_actual` de pg_basebackup, tar de snapshots) están excluidos en `.gitignore`; sus listados y logs sí se suben como evidencia.
