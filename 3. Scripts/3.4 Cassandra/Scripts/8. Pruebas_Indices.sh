#!/usr/bin/env bash
# =====================================================================
# EventoPe | Cassandra 4.1 | 8. Pruebas_Indices.sh
# Se ejecuta DENTRO del contenedor cass1 (ver runner del proyecto):
#   docker exec cass1 bash /tmp/s/08.sh
# Contenido:
#   A) Prueba de inicio de sesion y permisos de los 4 usuarios.
#   B) Carga masiva de datos de prueba (Parte B, solo para medir indices).
#   C) Por cada indice: SIN indice (ALLOW FILTERING) vs CON indice, con
#      TRACING ON. Se toma "Request complete" -> source_elapsed (microseg.)
#      promedio de 3 ejecuciones => ANTES / DESPUES / MEJORA %.
# =====================================================================
set -u
CQ="cqlsh localhost -u cassandra -p cassandra --request-timeout=300"
TMP=/tmp/s
RES=$TMP/resultado_indices_cassandra.txt
date

prueba() { # $1 usuario  $2 clave  $3 descripcion  $4 sentencia
  echo "--- [$1] $3"
  echo "    CQL: $4"
  out=$(cqlsh 127.0.0.1 -u "$1" -p "$2" --request-timeout=60 -e "CONSISTENCY LOCAL_ONE; $4" 2>&1)
  if echo "$out" | grep -qiE 'Unauthorized|has no .* permission|Error from server|AuthenticationFailed|Bad credentials'; then
    echo "    RESULTADO: DENEGADO -> $(echo "$out" | grep -oiE 'AuthenticationFailed.*|Unauthorized.*|Error from server.*' | head -1 | cut -c1-160)"
  else
    echo "    RESULTADO: PERMITIDO"; echo "$out" | sed 's/^/      /' | head -12
  fi
}

echo
echo "================ A) USUARIOS: INICIO DE SESION Y PERMISOS ================"
# Integrante 1: ROMANI PARIONA, JIM MENLY
prueba app_movil_cass Movil_2026 "lee sus entradas (debe PERMITIR)" \
  "SELECT nombre_evento, zona, estado FROM eventope_ks.entradas_por_usuario WHERE id_usuario = 1;"
prueba app_movil_cass Movil_2026 "lee lecturas de puerta (debe DENEGAR)" \
  "SELECT * FROM eventope_ks.lecturas_qr_por_evento WHERE id_evento = 1 AND fecha = '2026-12-15';"
# Integrante 2: GUTIERREZ MENDOZA, ANGIE CELESTE
prueba app_puerta_cass PuertaCass_2026 "registra lectura de prueba en evento 9999 (debe PERMITIR)" \
  "INSERT INTO eventope_ks.lecturas_qr_por_evento (id_evento, fecha, fecha_hora, id_lectura, id_entrada, id_puerta, id_dispositivo, resultado, latencia_ms) VALUES (9999, '2026-12-15', toTimestamp(now()), now(), 'PRUEBA', 'P-1', 'TAB-000', 'VALIDO', 100);"
prueba app_puerta_cass PuertaCass_2026 "lee entradas de asistentes (debe DENEGAR)" \
  "SELECT * FROM eventope_ks.entradas_por_usuario WHERE id_usuario = 1;"
# Integrante 3: PAICO LAZARO, SAMUEL JESUS
prueba analista_cass AnalistaCass_2026 "ejecuta UDA sobre el evento 1 (debe PERMITIR)" \
  "SELECT eventope_ks.uda_conteo_por_resultado(resultado) FROM eventope_ks.lecturas_qr_por_evento WHERE id_evento = 1 AND fecha = '2026-12-15';"
prueba analista_cass AnalistaCass_2026 "inserta una alerta (debe DENEGAR)" \
  "INSERT INTO eventope_ks.alertas_fraude_por_evento (id_evento, fecha_hora, id_entrada, motivo) VALUES (1, toTimestamp(now()), 'X', 'PRUEBA');"
# Integrante 4: CURI MAYTA, CARSON JOSE
prueba operador_backup_cass BackupCass_2026 "cuenta tokens para respaldo (debe PERMITIR)" \
  "SELECT COUNT(*) FROM eventope_ks.qr_token_activo;"
prueba operador_backup_cass BackupCass_2026 "vacia la tabla de aforo (debe DENEGAR)" \
  "TRUNCATE eventope_ks.aforo_por_puerta;"
prueba app_movil_cass ClaveIncorrecta "inicio de sesion con clave incorrecta (debe DENEGAR)" "SELECT now() FROM system.local;"
$CQ -e "DELETE FROM eventope_ks.lecturas_qr_por_evento WHERE id_evento = 9999 AND fecha = '2026-12-15';"

echo
echo "================ B) CARGA MASIVA (Parte B - datos de prueba) ================"
# 100 000 entradas (20 000 usuarios x 5); estado ANULADA = 0.5 %
awk 'BEGIN{ for(n=1;n<=100000;n++){ u=100000+int((n-1)/5)+1; e=1001+n%50;
  est=(n%200==0)?"ANULADA":((n%3==0)?"ACTIVA":"USADA");
  printf "%d,2026-%02d-%02d %02d:%02d:00-0500,%08x-0000-4000-8000-%012x,%d,EVENTO CARGA %d,GENERAL,%d.00,%s,EVC-%07d\n",
    u, 1+n%11, 1+n%28, n%24, n%60, 1, n, e, e, 60+(n%20)*10, est, n } }' > $TMP/bulk_entradas.csv
# 200 000 lecturas en 10 eventos; resultado BLOQUEADO = 0.5 %; dispositivo TAB-999 = 0.2 %
awk 'BEGIN{ for(n=1;n<=200000;n++){ e=1001+n%10;
  res=(n%200==0)?"BLOQUEADO":((n%10<7)?"VALIDO":((n%10<9)?"DUPLICADO":"QR_VENCIDO"));
  tab=(n%500==0)?"TAB-999":sprintf("TAB-%03d", n%20);
  printf "%d,2026-12-15,2026-12-15 %02d:%02d:%02d-0500,%08x-0000-11ee-8000-%012x,CARGA-%d,P-%d,%s,%s,%d\n",
    e, 18+int((n%14400)/3600), int((n%3600)/60), n%60, n, n, n, 1+n%3, tab, res, 80+n%400 } }' > $TMP/bulk_lecturas.csv
# 100 000 alertas en 50 eventos; motivo CLONACION = 0.5 %
awk 'BEGIN{ for(n=1;n<=100000;n++){ e=1001+n%50;
  mot=(n%200==0)?"CLONACION":((n%2==0)?"DUPLICADO":"QR_VENCIDO");
  printf "%d,2026-12-15 %02d:%02d:%02d-0500,CARGA-%d,%s,P-%d,TAB-%03d,%d\n",
    e, 18+int((n%14400)/3600), int((n%3600)/60), n%60, n, mot, 1+n%3, n%20, (mot=="CLONACION")?5:2 } }' > $TMP/bulk_alertas.csv
wc -l $TMP/bulk_*.csv

$CQ -e "COPY eventope_ks.entradas_por_usuario (id_usuario, fecha_compra, id_entrada, id_evento, nombre_evento, zona, precio, estado, codigo_serie) FROM '$TMP/bulk_entradas.csv' WITH HEADER = false AND CHUNKSIZE = 2000 AND MAXBATCHSIZE = 20;" | tail -3
$CQ -e "COPY eventope_ks.lecturas_qr_por_evento (id_evento, fecha, fecha_hora, id_lectura, id_entrada, id_puerta, id_dispositivo, resultado, latencia_ms) FROM '$TMP/bulk_lecturas.csv' WITH HEADER = false AND CHUNKSIZE = 2000 AND MAXBATCHSIZE = 20;" | tail -3
$CQ -e "COPY eventope_ks.alertas_fraude_por_evento (id_evento, fecha_hora, id_entrada, motivo, id_puerta, id_dispositivo, severidad) FROM '$TMP/bulk_alertas.csv' WITH HEADER = false AND CHUNKSIZE = 2000 AND MAXBATCHSIZE = 20;" | tail -3
nodetool flush eventope_ks

# --------------------------------------------------------------------
medir() { # $1 sentencia -> imprime microsegundos promedio (3 ejecuciones)
  local tot=0 n=0 us
  for k in 1 2 3; do
    us=$($CQ -e "USE eventope_ks; CONSISTENCY LOCAL_ONE; PAGING OFF; TRACING ON; $1" 2>/dev/null \
         | awk -F'|' '/Request complete/ {gsub(/ /,"",$4); print $4}' | tail -1)
    if [ -n "$us" ]; then tot=$((tot + us)); n=$((n + 1)); fi
  done
  if [ "$n" -gt 0 ]; then echo $((tot / n)); else echo 0; fi
}
filas() { # cantidad de filas que devuelve la sentencia
  $CQ -e "USE eventope_ks; CONSISTENCY LOCAL_ONE; PAGING OFF; $1" 2>/dev/null | grep -oE '^\(([0-9]+) rows\)' | grep -oE '[0-9]+'
}
esperar_indice() { # espera a que el indice termine de construirse
  for k in $(seq 1 60); do
    if $CQ -e "SELECT index_name FROM system.\"IndexInfo\" WHERE table_name = 'eventope_ks';" | grep -q "$1"; then return 0; fi
    sleep 2
  done
}
demo() { # $1 integrante $2 indice $3 sentencia_create $4 consulta
  echo
  echo "------------------------------------------------------------------"
  echo "Integrante: $1   Indice: $2"
  echo "Consulta  : $4"
  $CQ -e "DROP INDEX IF EXISTS eventope_ks.$2;"
  sleep 3
  local antes despues f
  echo ">> ANTES (sin indice, requiere ALLOW FILTERING = recorrido completo):"
  $CQ -e "USE eventope_ks; CONSISTENCY LOCAL_ONE; PAGING OFF; TRACING ON; ${4%;} ALLOW FILTERING;" 2>/dev/null \
     | grep -E 'Executing|Read|Scanned|Request complete|rows\)' | tail -8
  antes=$(medir "${4%;} ALLOW FILTERING;")
  $CQ -e "$3"
  esperar_indice "$2"
  echo ">> DESPUES (con indice $2):"
  $CQ -e "USE eventope_ks; CONSISTENCY LOCAL_ONE; PAGING OFF; TRACING ON; $4" 2>/dev/null \
     | grep -E 'Executing|index|Index|Read|Request complete|rows\)' | tail -8
  despues=$(medir "$4")
  f=$(filas "$4")
  awk -v a="$antes" -v d="$despues" -v i="$2" -v p="$1" -v f="$f" 'BEGIN{
    m=(a>0)?(a-d)*100/a:0;
    printf "RESULTADO | %-26s | %-34s | filas=%-5s | ANTES=%9.2f ms | DESPUES=%9.2f ms | MEJORA=%6.1f %%\n", i, p, f, a/1000, d/1000, m }' | tee -a $RES
}

echo
echo "================ C) DEMOSTRACION DE INDICES (TRACING) ================"
: > $RES
demo "ROMANI PARIONA, JIM MENLY" idx_entrada_estado \
  "CREATE INDEX idx_entrada_estado ON eventope_ks.entradas_por_usuario (estado);" \
  "SELECT id_usuario, id_entrada, nombre_evento FROM entradas_por_usuario WHERE estado = 'ANULADA';"
demo "GUTIERREZ MENDOZA, ANGIE CELESTE" idx_lectura_resultado \
  "CREATE INDEX idx_lectura_resultado ON eventope_ks.lecturas_qr_por_evento (resultado);" \
  "SELECT id_evento, fecha_hora, id_entrada FROM lecturas_qr_por_evento WHERE resultado = 'BLOQUEADO';"
demo "PAICO LAZARO, SAMUEL JESUS" idx_alerta_motivo \
  "CREATE INDEX idx_alerta_motivo ON eventope_ks.alertas_fraude_por_evento (motivo);" \
  "SELECT id_evento, fecha_hora, id_entrada FROM alertas_fraude_por_evento WHERE motivo = 'CLONACION';"
demo "CURI MAYTA, CARSON JOSE" idx_lectura_dispositivo \
  "CREATE INDEX idx_lectura_dispositivo ON eventope_ks.lecturas_qr_por_evento (id_dispositivo);" \
  "SELECT id_evento, fecha_hora, resultado FROM lecturas_qr_por_evento WHERE id_dispositivo = 'TAB-999';"

echo
echo "================ RESUMEN (copiar a la tabla del informe) ================"
cat $RES
date
echo "=== FIN: pruebas de usuarios e indices de Cassandra ==="
