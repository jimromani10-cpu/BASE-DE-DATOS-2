// =====================================================================
// EventoPe | MongoDB 7.0 | 8. Pruebas_Indices.js
// Demostracion de indices: explain("executionStats") ANTES y DESPUES y
// tiempo promedio de 20 ejecuciones (ANTES / DESPUES / MEJORA %).
// Requiere la PARTE B de "5. Data.js".
// =====================================================================
db = db.getSiblingDB('eventope_nosql');
db.demo_indice_resultado.drop();

function resumenPlan(exp) {
  const s = exp.executionStats;
  let etapa = exp.queryPlanner.winningPlan;
  const etapas = [];
  while (etapa) { etapas.push(etapa.stage + (etapa.indexName ? '(' + etapa.indexName + ')' : ''));
                  etapa = etapa.inputStage; }
  return { plan: etapas.join(' <- '), nReturned: s.nReturned, totalKeysExamined: s.totalKeysExamined,
           totalDocsExamined: s.totalDocsExamined, executionTimeMillis: s.executionTimeMillis };
}

function medir(fn, rep) {
  for (let i = 0; i < 3; i++) fn();                 // calentamiento
  const t0 = Date.now();
  for (let i = 0; i < rep; i++) fn();
  return (Date.now() - t0) / rep;
}

function demo(nombre, autor, coleccion, claves, filtro, orden, limite) {
  const c = db.getCollection(coleccion);
  const consulta = () => { let q = c.find(filtro); if (orden) q = q.sort(orden); if (limite) q = q.limit(limite); return q; };
  print('\n---------- ' + nombre + ' (' + autor + ') ----------');
  try { c.dropIndex(nombre); } catch (e) { /* no existia */ }

  print('ANTES (sin indice):');
  printjson(resumenPlan(consulta().explain('executionStats')));
  const antes = medir(() => consulta().toArray(), 20);

  c.createIndex(claves, { name: nombre });
  print('DESPUES (con indice ' + nombre + '):');
  printjson(resumenPlan(consulta().explain('executionStats')));
  const despues = medir(() => consulta().toArray(), 20);

  const mejora = Math.round(10000 * (antes - despues) / antes) / 100;
  print(nombre + ' | Tiempo ANTES: ' + antes.toFixed(3) + ' ms | DESPUES: ' + despues.toFixed(3) +
        ' ms | Mejora: ' + mejora.toFixed(2) + ' %');
  db.demo_indice_resultado.insertOne({ indice: nombre, autor: autor, coleccion: coleccion,
    ms_antes: antes, ms_despues: despues, mejora_pct: mejora, medido_en: new Date() });
}

// Integrante 1
demo('idx_evento_categoria_fecha', 'ROMANI PARIONA, JIM MENLY', 'eventos_catalogo',
     { categoria: 1, 'fechas.inicio': 1 },
     { categoria: 'TEATRO', 'fechas.inicio': { $gte: ISODate('2026-06-01T00:00:00Z'), $lt: ISODate('2026-07-01T00:00:00Z') } },
     { 'fechas.inicio': 1 }, 50);

// Integrante 2
demo('idx_resena_evento_fecha', 'GUTIERREZ MENDOZA, ANGIE CELESTE', 'resenas_evento',
     { id_evento: 1, fecha: -1 }, { id_evento: 120077 }, { fecha: -1 }, 20);

// Integrante 3
demo('idx_tele_evento_resultado_fecha', 'PAICO LAZARO, SAMUEL JESUS', 'telemetria_puerta',
     { id_evento: 1, resultado: 1, fecha_hora: 1 },
     { id_evento: 1, resultado: 'QR_VENCIDO',
       fecha_hora: { $gte: ISODate('2026-12-16T01:00:00Z'), $lt: ISODate('2026-12-16T03:00:00Z') } },
     null, 0);

// Integrante 4
demo('idx_perfil_historial_evento', 'CURI MAYTA, CARSON JOSE', 'perfiles_asistente',
     { 'historial.id_evento': 1 }, { 'historial.id_evento': 123456 }, null, 0);

print('\n################ RESUMEN DE INDICES (copiar al informe) ################');
db.demo_indice_resultado.find({}, { _id: 0, indice: 1, autor: 1, ms_antes: 1, ms_despues: 1, mejora_pct: 1 })
  .forEach(printjson);
