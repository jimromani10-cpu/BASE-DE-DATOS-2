#!/bin/bash
# EventoPe | Hadoop Streaming | REDUCER
# Entrada : "origen|dimension <TAB> valor" (agrupado por clave por el framework)
# Salida  : origen|dimension <TAB> cantidad <TAB> suma <TAB> promedio
awk -F'\t' '{ c[$1]++; s[$1] += $2 }
END { for (k in c) printf "%s\t%d\t%.2f\t%.2f\n", k, c[k], s[k], s[k] / c[k] }'
