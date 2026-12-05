// =====================================================================
// EventoPe | MongoDB 7.0 | Replicacion\Scripts\2. Verificar_Replicacion.js
// Evidencia de la replicacion ASINCRONICA del replica set rs0.
//   docker exec mongo1 mongosh "mongodb://admin:Admin_2026@mongo1:27017,mongo2:27017,mongo3:27017/?replicaSet=rs0&authSource=admin" --quiet /tmp/s/r2.js
// =====================================================================
const URI_NODO = h => 'mongodb://admin:Admin_2026@' + h + ':27017/?directConnection=true&authSource=admin';

print('=== 1) Configuracion del replica set ===');
const conf = rs.conf();
print('Nombre: ' + conf._id + ' | version: ' + conf.version + ' | nodos: ' + conf.members.length);
conf.members.forEach(m => print('  ' + m.host + '  prioridad=' + m.priority + '  votos=' + m.votes));

print('\n=== 2) Estado de cada nodo (rs.status) ===');
rs.status().members.forEach(m => print('  ' + m.name.padEnd(14) + m.stateStr.padEnd(10) +
  ' salud=' + m.health + '  optime=' + (m.optimeDate ? m.optimeDate.toISOString() : '-') +
  '  sincroniza_desde=' + (m.syncSourceHost || '-')));

print('\n=== 3) Oplog del primario y retraso de los secundarios ===');
rs.printReplicationInfo();
rs.printSecondaryReplicationInfo();

print('\n=== 4) Prueba: escritura en el PRIMARIO con w:1 (confirmacion asincronica) ===');
const prim = db.getSiblingDB('eventope_nosql');
const marca = 'replica-' + Date.now();
const t0 = Date.now();
prim.prueba_replicacion.insertOne({ marca: marca, escrito_en: new Date() }, { writeConcern: { w: 1 } });
print('Escrito en el primario en ' + (Date.now() - t0) + ' ms con w:1 (no espera a los secundarios)');

print('\n=== 5) Lectura directa en cada SECUNDARIO hasta ver el documento ===');
rs.status().members.filter(m => m.stateStr === 'SECONDARY').forEach(m => {
  const conn = new Mongo(URI_NODO(m.name.split(':')[0]));
  conn.setReadPref('secondary');
  const d = conn.getDB('eventope_nosql');
  const inicio = Date.now();
  let doc = null;
  for (let i = 0; i < 100 && !doc; i++) { doc = d.prueba_replicacion.findOne({ marca: marca }); if (!doc) sleep(20); }
  print('  ' + m.name + ': ' + (doc ? 'documento replicado, visible tras ~' + (Date.now() - inicio) + ' ms' : 'NO llego'));
  print('  ' + m.name + ': documentos en eventos_catalogo = ' + d.eventos_catalogo.countDocuments({}));
  try {
    d.prueba_replicacion.insertOne({ marca: 'no-permitido' });
  } catch (e) {
    print('  ' + m.name + ': escritura RECHAZADA en secundario (esperado) -> ' + e.message);
  }
  conn.close();
});

print('\n=== 6) Escritura con w:"majority" (espera confirmacion de 2 de 3 nodos) ===');
const t1 = Date.now();
prim.prueba_replicacion.insertOne({ marca: marca + '-majority', escrito_en: new Date() },
                                  { writeConcern: { w: 'majority', wtimeout: 5000 } });
print('Confirmado por la mayoria en ' + (Date.now() - t1) + ' ms');
prim.prueba_replicacion.drop();
