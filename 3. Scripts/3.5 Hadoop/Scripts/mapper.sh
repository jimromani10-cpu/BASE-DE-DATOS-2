#!/bin/bash
# EventoPe | Hadoop Streaming | MAPPER
# Entrada (CSV unificado): origen,dimension,valor
#   accesos -> postgresql|mongodb|cassandra , resultado    , latencia_ms
#   ventas  -> postgresql|oracle            , macro_region , monto
# Salida   : "origen|dimension <TAB> valor"
awk -F',' 'NF >= 2 && $1 != "origen" && $2 != "" {
  v = ($3 == "" ? 0 : $3);
  printf "%s|%s\t%s\n", $1, $2, v
}'
