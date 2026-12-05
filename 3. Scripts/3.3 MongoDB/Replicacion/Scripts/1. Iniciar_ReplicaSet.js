// =====================================================================
// EventoPe | MongoDB 7.0 | Replicacion\Scripts\1. Iniciar_ReplicaSet.js
// Ejecutar UNA vez, dentro de mongo1 y SIN usuario (excepcion localhost):
//   docker exec mongo1 mongosh --quiet /tmp/s/r1.js
// 1) Inicia el replica set rs0 con 3 nodos.
// 2) Espera a que exista un PRIMARIO.
// 3) Crea el usuario administrador (root) del laboratorio.
// =====================================================================
const config = {
  _id: 'rs0',
  members: [
    { _id: 0, host: 'mongo1:27017', priority: 2 },
    { _id: 1, host: 'mongo2:27017', priority: 1 },
    { _id: 2, host: 'mongo3:27017', priority: 1 }
  ]
};

try {
  printjson(rs.initiate(config));
} catch (e) {
  print('rs.initiate: ' + e.message + ' (si ya estaba iniciado, se continua)');
}

// Espera hasta 60 s a que este nodo sea PRIMARIO
for (let i = 0; i < 30; i++) {
  if (db.hello().isWritablePrimary) break;
  sleep(2000);
}
print('Este nodo es primario: ' + db.hello().isWritablePrimary);

const admin = db.getSiblingDB('admin');
try {
  admin.createUser({ user: 'admin', pwd: 'Admin_2026', roles: [{ role: 'root', db: 'admin' }] });
  print('Usuario admin creado');
} catch (e) {
  print('createUser: ' + e.message);
}
