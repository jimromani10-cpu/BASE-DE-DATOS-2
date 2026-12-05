// =====================================================================
// EventoPe | MongoDB 7.0 | 2. Indices.js
// Un indice por integrante (+ 2dsphere de apoyo para consultas geograficas).
// La demostracion ANTES / DESPUES con explain("executionStats") esta en
// "8. Pruebas_Indices.js".
// =====================================================================
db = db.getSiblingDB('eventope_nosql');

// Integrante 1: ROMANI PARIONA, JIM MENLY
// Compuesto: catalogo por categoria y fecha de inicio (filtros de la app)
db.eventos_catalogo.createIndex({ categoria: 1, 'fechas.inicio': 1 }, { name: 'idx_evento_categoria_fecha' });

// Integrante 2: GUTIERREZ MENDOZA, ANGIE CELESTE
// Compuesto: ultimas resenas de un evento
db.resenas_evento.createIndex({ id_evento: 1, fecha: -1 }, { name: 'idx_resena_evento_fecha' });

// Integrante 3: PAICO LAZARO, SAMUEL JESUS
// Compuesto: panel anti-fraude (evento, resultado, hora)
db.telemetria_puerta.createIndex({ id_evento: 1, resultado: 1, fecha_hora: 1 }, { name: 'idx_tele_evento_resultado_fecha' });

// Integrante 4: CURI MAYTA, CARSON JOSE
// Multikey: asistentes que fueron a un evento (campo dentro de un arreglo)
db.perfiles_asistente.createIndex({ 'historial.id_evento': 1 }, { name: 'idx_perfil_historial_evento' });

// Apoyo: indice geoespacial para "eventos cerca de mi" ($geoNear)
db.eventos_catalogo.createIndex({ 'recinto.ubicacion': '2dsphere' }, { name: 'idx_evento_ubicacion_2dsphere' });

// Verificacion
['eventos_catalogo', 'perfiles_asistente', 'resenas_evento', 'telemetria_puerta'].forEach(c => {
  print('--- ' + c + ' ---');
  db.getCollection(c).getIndexes().forEach(i => print('  ' + i.name + '  ' + JSON.stringify(i.key)));
});
