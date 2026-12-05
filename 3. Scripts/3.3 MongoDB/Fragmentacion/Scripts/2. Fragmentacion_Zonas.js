// =====================================================================
// EventoPe | MongoDB 7.0 | Fragmentacion\Scripts\2. Fragmentacion_Zonas.js
// Ejecutar contra mongos:
//   docker exec mongos mongosh --quiet /tmp/s/f2.js
// Coleccion fragmentada : eventope_nosql.telemetria_puerta
// Clave de fragmentacion: { macro_region: 1, id_evento: 1 }
// Criterio: las lecturas de puerta se escriben y consultan por evento y la
//   operacion se organiza por region. Con ZONE SHARDING cada macro-region
//   vive en un fragmento fisico definido:
//     F1 ZONA_LIMA      (shard rs_lima)     : macro_region = 'LIMA'
//     F2 ZONA_REGIONES  (shard rs_regiones) : macro_region IN ('NORTE','SUR','CENTRO_ORIENTE')
// =====================================================================
const NS = 'eventope_nosql.telemetria_puerta';
const MACRO = ['LIMA', 'NORTE', 'SUR', 'CENTRO_ORIENTE'];
db = db.getSiblingDB('eventope_nosql');
db.dropDatabase();

print('=== 1) Zonas: cada shard atiende un grupo de regiones ===');
sh.addShardToZone('rs_lima', 'ZONA_LIMA');
sh.addShardToZone('rs_regiones', 'ZONA_REGIONES');

sh.enableSharding('eventope_nosql');
db.telemetria_puerta.createIndex({ macro_region: 1, id_evento: 1 });

// Rangos de la clave asignados a cada zona (limite superior exclusivo)
sh.updateZoneKeyRange(NS, { macro_region: 'LIMA', id_evento: MinKey() }, { macro_region: 'LIMA', id_evento: MaxKey() }, 'ZONA_LIMA');
['CENTRO_ORIENTE', 'NORTE', 'SUR'].forEach(r =>
  sh.updateZoneKeyRange(NS, { macro_region: r, id_evento: MinKey() }, { macro_region: r, id_evento: MaxKey() }, 'ZONA_REGIONES'));

sh.shardCollection(NS, { macro_region: 1, id_evento: 1 });

print('=== 2) Carga de 4 000 lecturas (1 000 por macro-region) ===');
const docs = [];
for (let i = 1; i <= 4000; i++) {
  docs.push({ id_evento: 1 + (i % 40), id_entrada: 'ENT-' + i, id_puerta: 'P-' + (1 + i % 3),
              id_dispositivo: 'TAB-' + (i % 20), fecha_hora: new Date(),
              resultado: i % 10 >= 8 ? 'QR_VENCIDO' : 'VALIDO', latencia_ms: 20 + i % 100,
              macro_region: MACRO[i % 4] });
}
db.telemetria_puerta.insertMany(docs);
sleep(3000);

print('=== 3) Definicion de fragmentos (zonas y rangos) ===');
db.getSiblingDB('config').tags.find({ ns: NS }, { _id: 0, tag: 1, min: 1, max: 1 }).forEach(printjson);

print('=== 4) Distribucion de documentos por fragmento ===');
db.telemetria_puerta.getShardDistribution();
db.telemetria_puerta.aggregate([
  { $group: { _id: '$macro_region', documentos: { $sum: 1 } } }, { $sort: { _id: 1 } }
]).forEach(printjson);

print('=== 5) Consulta dirigida a UN fragmento (SINGLE_SHARD) ===');
const e1 = db.telemetria_puerta.find({ macro_region: 'SUR', id_evento: 7 }).explain();
print('Etapa ganadora: ' + e1.queryPlanner.winningPlan.stage + ' | shards consultados: ' +
      e1.queryPlanner.winningPlan.shards.map(s => s.shardName).join(', '));

print('=== 6) Consulta global (SHARD_MERGE: reconstruye la coleccion completa) ===');
const e2 = db.telemetria_puerta.find({ resultado: 'QR_VENCIDO' }).explain();
print('Etapa ganadora: ' + e2.queryPlanner.winningPlan.stage + ' | shards consultados: ' +
      e2.queryPlanner.winningPlan.shards.map(s => s.shardName).join(', '));

print('=== 7) Verificacion directa en cada shard ===');
['shard-lima:27017', 'shard-regiones:27017'].forEach(h => {
  const c = new Mongo(h + '/?directConnection=true');
  const r = c.getDB('eventope_nosql').telemetria_puerta.aggregate([
    { $group: { _id: '$macro_region', n: { $sum: 1 } } }, { $sort: { _id: 1 } }]).toArray();
  print('  ' + h + ' -> ' + JSON.stringify(r));
});
