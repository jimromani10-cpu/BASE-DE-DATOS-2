// =====================================================================
// EventoPe | MongoDB 7.0 | Fragmentacion\Scripts\1. Iniciar_Sharding.js
// Ejecutar desde el contenedor cfg1:
//   docker exec cfg1 mongosh --quiet /tmp/s/f1.js
// Inicia los replica sets del cluster y registra los fragmentos (shards).
// =====================================================================
function iniciar(host, conf) {
  const c = new Mongo(host + '/?directConnection=true');
  try { printjson(c.getDB('admin').runCommand({ replSetInitiate: conf })); }
  catch (e) { print(host + ': ' + e.message + ' (si ya estaba iniciado, se continua)'); }
  for (let i = 0; i < 30; i++) {
    if (c.getDB('admin').runCommand({ hello: 1 }).isWritablePrimary) break;
    sleep(2000);
  }
  print(host + ' primario listo: ' + c.getDB('admin').runCommand({ hello: 1 }).isWritablePrimary);
}

iniciar('cfg1:27017',           { _id: 'cfgrs', configsvr: true, members: [{ _id: 0, host: 'cfg1:27017' }] });
iniciar('shard-lima:27017',     { _id: 'rs_lima',     members: [{ _id: 0, host: 'shard-lima:27017' }] });
iniciar('shard-regiones:27017', { _id: 'rs_regiones', members: [{ _id: 0, host: 'shard-regiones:27017' }] });

// Espera a que mongos responda
let m = null;
for (let i = 0; i < 30 && !m; i++) {
  try { m = new Mongo('mongos:27017'); m.getDB('admin').runCommand({ ping: 1 }); }
  catch (e) { m = null; sleep(3000); }
}
const adm = m.getDB('admin');
printjson(adm.runCommand({ addShard: 'rs_lima/shard-lima:27017', name: 'rs_lima' }));
printjson(adm.runCommand({ addShard: 'rs_regiones/shard-regiones:27017', name: 'rs_regiones' }));
printjson(adm.runCommand({ listShards: 1 }).shards);
