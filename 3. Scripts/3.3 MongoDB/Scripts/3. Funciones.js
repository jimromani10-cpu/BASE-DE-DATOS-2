// =====================================================================
// EventoPe | MongoDB 7.0 | 3. Funciones.js
// MongoDB no tiene procedimientos almacenados: el equivalente recomendado
// son funciones de aplicacion (aqui en mongosh) que usan transacciones
// multi-documento y pipelines de agregacion, mas VISTAS en el servidor.
// Uso: load("3. Funciones.js") desde mongosh, o ejecutar el archivo
// (al final se prueban las 4 funciones si ya existen datos).
// =====================================================================
db = db.getSiblingDB('eventope_nosql');

// ---------------------------------------------------------------------
// Integrante 1: ROMANI PARIONA, JIM MENLY
// registrarResena: inserta la resena y recalcula el rating del evento
// en UNA transaccion ACID multi-documento (requiere replica set).
// ---------------------------------------------------------------------
function registrarResena(idEvento, idUsuario, calificacion, comentario) {
  if (calificacion < 1 || calificacion > 5) throw new Error('Calificacion fuera de rango (1 a 5)');
  const session = db.getMongo().startSession();
  const sdb = session.getDatabase('eventope_nosql');
  session.startTransaction({ readConcern: { level: 'snapshot' }, writeConcern: { w: 'majority' } });
  try {
    const ev = sdb.eventos_catalogo.findOne({ _id: idEvento }, { rating: 1, 'recinto.macro_region': 1 });
    if (!ev) throw new Error('El evento ' + idEvento + ' no existe');
    if (sdb.resenas_evento.findOne({ id_evento: idEvento, id_usuario: idUsuario })) {
      throw new Error('El usuario ' + idUsuario + ' ya califico el evento ' + idEvento);
    }
    const asistio = sdb.perfiles_asistente.countDocuments({ _id: idUsuario, 'historial.id_evento': idEvento }) > 0;
    sdb.resenas_evento.insertOne({
      id_evento: idEvento, id_usuario: idUsuario, calificacion: calificacion,
      comentario: comentario, fecha: new Date(), votos_utiles: 0,
      verificada: asistio, macro_region: ev.recinto.macro_region
    });
    const total = ev.rating.total + 1;
    const promedio = Math.round(((ev.rating.promedio * ev.rating.total) + calificacion) / total * 100) / 100;
    sdb.eventos_catalogo.updateOne({ _id: idEvento },
      { $set: { 'rating.promedio': promedio, 'rating.total': total, actualizado: new Date() } });
    session.commitTransaction();
    return { id_evento: idEvento, nuevo_promedio: promedio, total_resenas: total, verificada: asistio };
  } catch (e) {
    session.abortTransaction();
    throw e;
  } finally {
    session.endSession();
  }
}

// ---------------------------------------------------------------------
// Integrante 2: GUTIERREZ MENDOZA, ANGIE CELESTE
// recomendarEventos: eventos publicados segun las categorias preferidas,
// priorizando la macro-region del asistente y el mejor rating.
// ---------------------------------------------------------------------
function recomendarEventos(idUsuario, limite) {
  limite = limite || 5;
  const p = db.perfiles_asistente.findOne({ _id: idUsuario });
  if (!p) throw new Error('No existe el perfil ' + idUsuario);
  const vistos = (p.historial || []).map(h => h.id_evento);
  return db.eventos_catalogo.aggregate([
    { $match: { estado: 'PUBLICADO', categoria: { $in: p.preferencias.categorias }, _id: { $nin: vistos } } },
    { $addFields: {
        misma_region: { $cond: [{ $eq: ['$recinto.macro_region', p.macro_region] }, 1, 0] },
        precio_desde: { $min: '$zonas.precio' } } },
    { $sort: { misma_region: -1, 'rating.promedio': -1, 'fechas.inicio': 1 } },
    { $limit: limite },
    { $project: { _id: 0, id_evento: '$_id', nombre: 1, categoria: 1, region: '$recinto.region',
                  inicio: '$fechas.inicio', precio_desde: 1, rating: '$rating.promedio', misma_region: 1 } }
  ]).toArray();
}

// ---------------------------------------------------------------------
// Integrante 3: PAICO LAZARO, SAMUEL JESUS
// registrarLecturaPuerta: registra la lectura del QR y detecta reingresos
// ---------------------------------------------------------------------
function registrarLecturaPuerta(idEvento, idEntrada, idPuerta, idDispositivo, qrVigente) {
  const ev = db.eventos_catalogo.findOne({ _id: idEvento }, { 'recinto.macro_region': 1 });
  if (!ev) throw new Error('El evento ' + idEvento + ' no existe');
  const previo = db.telemetria_puerta.findOne({ id_evento: idEvento, id_entrada: idEntrada, resultado: 'VALIDO' });
  const resultado = previo ? 'DUPLICADO' : (qrVigente ? 'VALIDO' : 'QR_VENCIDO');
  db.telemetria_puerta.insertOne({
    id_evento: idEvento, id_entrada: idEntrada, id_puerta: idPuerta, id_dispositivo: idDispositivo,
    fecha_hora: new Date(), resultado: resultado, latencia_ms: 35, bateria_pct: 80,
    macro_region: ev.recinto.macro_region, app_version: '2.4.1'
  });
  return { id_entrada: idEntrada, resultado: resultado, puerta_anterior: previo ? previo.id_puerta : null };
}

// ---------------------------------------------------------------------
// Integrante 4: CURI MAYTA, CARSON JOSE
// reporteAforoEvento: ingresos y rechazos por puerta y % de aforo usado
// ---------------------------------------------------------------------
function reporteAforoEvento(idEvento) {
  const ev = db.eventos_catalogo.findOne({ _id: idEvento }, { nombre: 1, 'recinto.aforo': 1 });
  if (!ev) throw new Error('El evento ' + idEvento + ' no existe');
  const puertas = db.telemetria_puerta.aggregate([
    { $match: { id_evento: idEvento } },
    { $group: { _id: '$id_puerta',
                ingresos: { $sum: { $cond: [{ $eq: ['$resultado', 'VALIDO'] }, 1, 0] } },
                rechazos: { $sum: { $cond: [{ $ne: ['$resultado', 'VALIDO'] }, 1, 0] } },
                latencia_prom_ms: { $avg: '$latencia_ms' } } },
    { $sort: { _id: 1 } }
  ]).toArray();
  const ingresos = puertas.reduce((a, p) => a + p.ingresos, 0);
  return {
    evento: ev.nombre, aforo: ev.recinto.aforo, ingresos_totales: ingresos,
    pct_aforo: Math.round(10000 * ingresos / ev.recinto.aforo) / 100,
    puertas: puertas
  };
}

// ---------------------------------------------------------------------
// Vistas en el servidor (objetos persistentes de la base)
// ---------------------------------------------------------------------
db.v_eventos_proximos.drop();
db.createView('v_eventos_proximos', 'eventos_catalogo', [
  { $match: { estado: 'PUBLICADO' } },
  { $project: { nombre: 1, categoria: 1, inicio: '$fechas.inicio', region: '$recinto.region',
                macro_region: '$recinto.macro_region', precio_desde: { $min: '$zonas.precio' },
                rating: '$rating.promedio' } },
  { $sort: { inicio: 1 } }
]);

db.v_rechazos_por_puerta.drop();
db.createView('v_rechazos_por_puerta', 'telemetria_puerta', [
  { $match: { resultado: { $ne: 'VALIDO' } } },
  { $group: { _id: { evento: '$id_evento', puerta: '$id_puerta', resultado: '$resultado' }, total: { $sum: 1 } } },
  { $sort: { total: -1 } }
]);
print('Funciones definidas: registrarResena, recomendarEventos, registrarLecturaPuerta, reporteAforoEvento');
print('Vistas creadas: v_eventos_proximos, v_rechazos_por_puerta');

// ---------------------------------------------------------------------
// Pruebas (solo si ya se cargaron los datos con "5. Data.js")
// ---------------------------------------------------------------------
if (db.eventos_catalogo.countDocuments({}) > 0) {
  print('\n=== Integrante 1: registrarResena(45, 7, 5, ...) ===');
  db.resenas_evento.deleteMany({ id_evento: 45, id_usuario: 7 });
  printjson(registrarResena(45, 7, 5, 'Excelente organizacion y sonido'));
  print('--- Caso de error: la misma resena otra vez ---');
  try { registrarResena(45, 7, 4, 'duplicada'); } catch (e) { print('ERROR esperado: ' + e.message); }
  print('--- Caso de error: calificacion 9 ---');
  try { registrarResena(45, 8, 9, 'fuera de rango'); } catch (e) { print('ERROR esperado: ' + e.message); }

  print('\n=== Integrante 2: recomendarEventos(10, 5) ===');
  printjson(recomendarEventos(10, 5));

  print('\n=== Integrante 3: registrarLecturaPuerta (VALIDO y luego DUPLICADO) ===');
  db.telemetria_puerta.deleteMany({ id_entrada: 'PRUEBA-ENTRADA-0001' });
  printjson(registrarLecturaPuerta(1, 'PRUEBA-ENTRADA-0001', 'P-1', 'TAB-001', true));
  printjson(registrarLecturaPuerta(1, 'PRUEBA-ENTRADA-0001', 'P-2', 'TAB-007', true));
  printjson(registrarLecturaPuerta(1, 'PRUEBA-ENTRADA-0002', 'P-3', 'TAB-010', false));

  print('\n=== Integrante 4: reporteAforoEvento(1) ===');
  printjson(reporteAforoEvento(1));

  print('\n=== Vista v_eventos_proximos (5 primeros) ===');
  printjson(db.v_eventos_proximos.find().limit(5).toArray());
}
