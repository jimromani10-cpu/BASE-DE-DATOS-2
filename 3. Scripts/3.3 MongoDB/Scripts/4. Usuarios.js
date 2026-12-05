// =====================================================================
// EventoPe | MongoDB 7.0 | 4. Usuarios.js
// Roles personalizados (privilegios minimos) + 1 usuario por integrante.
// Ejecutar como admin (root). Al final se prueba el inicio de sesion de
// cada usuario y una operacion NO permitida.
// Contrasenas SOLO de laboratorio.
// =====================================================================
db = db.getSiblingDB('eventope_nosql');
const DB = 'eventope_nosql';
const URI_RS = 'mongodb://mongo1:27017,mongo2:27017,mongo3:27017/?replicaSet=rs0';

// Limpieza para re-ejecutar
['app_catalogo', 'app_resenas', 'app_puerta_nosql', 'analista_nosql'].forEach(u => {
  if (db.getUser(u)) db.dropUser(u);
});
['rol_app_catalogo', 'rol_app_resenas', 'rol_dispositivo_puerta', 'rol_analista_nosql'].forEach(r => {
  if (db.getRole(r)) db.dropRole(r);
});

// ---------------------------------------------------------------------
// Integrante 1: ROMANI PARIONA, JIM MENLY -> app_catalogo
// Backend del catalogo: lee y actualiza eventos (no borra)
// ---------------------------------------------------------------------
db.createRole({
  role: 'rol_app_catalogo',
  privileges: [
    { resource: { db: DB, collection: 'eventos_catalogo' },   actions: ['find', 'insert', 'update'] },
    { resource: { db: DB, collection: 'v_eventos_proximos' }, actions: ['find'] }
  ],
  roles: []
});
db.createUser({ user: 'app_catalogo', pwd: 'Catalogo_2026', roles: ['rol_app_catalogo'] });

// ---------------------------------------------------------------------
// Integrante 2: GUTIERREZ MENDOZA, ANGIE CELESTE -> app_resenas
// Microservicio de resenas: inserta resenas y actualiza el rating
// ---------------------------------------------------------------------
db.createRole({
  role: 'rol_app_resenas',
  privileges: [
    { resource: { db: DB, collection: 'resenas_evento' },     actions: ['find', 'insert'] },
    { resource: { db: DB, collection: 'eventos_catalogo' },   actions: ['find', 'update'] },
    { resource: { db: DB, collection: 'perfiles_asistente' }, actions: ['find'] }
  ],
  roles: []
});
db.createUser({ user: 'app_resenas', pwd: 'Resenas_2026', roles: ['rol_app_resenas'] });

// ---------------------------------------------------------------------
// Integrante 3: PAICO LAZARO, SAMUEL JESUS -> app_puerta_nosql
// Tablets de puerta: solo insertan lecturas y consultan el evento
// ---------------------------------------------------------------------
db.createRole({
  role: 'rol_dispositivo_puerta',
  privileges: [
    { resource: { db: DB, collection: 'telemetria_puerta' }, actions: ['find', 'insert'] },
    { resource: { db: DB, collection: 'eventos_catalogo' },  actions: ['find'] }
  ],
  roles: []
});
db.createUser({ user: 'app_puerta_nosql', pwd: 'PuertaNoSQL_2026', roles: ['rol_dispositivo_puerta'] });

// ---------------------------------------------------------------------
// Integrante 4: CURI MAYTA, CARSON JOSE -> analista_nosql
// Analista BI: solo lectura en toda la base (sin escritura)
// ---------------------------------------------------------------------
db.createRole({
  role: 'rol_analista_nosql',
  privileges: [],
  roles: [{ role: 'read', db: DB }]
});
db.createUser({ user: 'analista_nosql', pwd: 'Analista_2026', roles: ['rol_analista_nosql'] });

// Verificacion
print('=== Usuarios y roles en ' + DB + ' ===');
db.getUsers().users.forEach(u => print('  ' + u.user + '  -> ' + u.roles.map(r => r.role).join(', ')));

// ---------------------------------------------------------------------
// Prueba de inicio de sesion y de privilegios
// ---------------------------------------------------------------------
function probar(usuario, clave, permitido, prohibido) {
  print('\n--- Login: ' + usuario + ' ---');
  const conn = new Mongo(URI_RS);
  const d = conn.getDB(DB);
  d.auth(usuario, clave);
  printjson(d.runCommand({ connectionStatus: 1 }).authInfo.authenticatedUsers);
  try { print('PERMITIDO -> ' + permitido.txt + ': ' + JSON.stringify(permitido.fn(d))); }
  catch (e) { print('Error inesperado: ' + e.message); }
  try { prohibido.fn(d); print('ATENCION: la operacion prohibida se ejecuto'); }
  catch (e) { print('DENEGADO (esperado) -> ' + prohibido.txt + ': ' + e.message); }
  conn.close();
}

probar('app_catalogo', 'Catalogo_2026',
  { txt: 'contar eventos', fn: d => d.eventos_catalogo.countDocuments({}) },
  { txt: 'borrar eventos', fn: d => d.eventos_catalogo.deleteMany({}) });

probar('app_resenas', 'Resenas_2026',
  { txt: 'contar resenas', fn: d => d.resenas_evento.countDocuments({}) },
  { txt: 'leer telemetria', fn: d => d.telemetria_puerta.findOne() });

probar('app_puerta_nosql', 'PuertaNoSQL_2026',
  { txt: 'insertar lectura', fn: d => d.telemetria_puerta.insertOne({
      id_evento: 1, id_entrada: 'LOGIN-TEST', id_puerta: 'P-1', id_dispositivo: 'TAB-001',
      fecha_hora: new Date(), resultado: 'NO_EXISTE', macro_region: 'LIMA' }).acknowledged },
  { txt: 'leer perfiles', fn: d => d.perfiles_asistente.findOne() });

probar('analista_nosql', 'Analista_2026',
  { txt: 'contar perfiles', fn: d => d.perfiles_asistente.countDocuments({}) },
  { txt: 'insertar resena', fn: d => d.resenas_evento.insertOne({ id_evento: 1, id_usuario: 1, calificacion: 5, fecha: new Date() }) });
