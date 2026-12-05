// =====================================================================
// EventoPe | MongoDB 7.0 | 6. Consultas.js
// Consultas NoSQL (pipelines de agregacion) que responden preguntas de
// negocio del proyecto. Una por integrante.
// =====================================================================
db = db.getSiblingDB('eventope_nosql');

// ---------------------------------------------------------------------
// Consulta 1 - Integrante 1: ROMANI PARIONA, JIM MENLY
// Pregunta: En la proxima temporada (dic-2026 a ene-2027), cuales son los
// eventos publicados mas baratos por categoria y macro-region?
// (para armar la portada del catalogo con la mejor oferta de cada zona)
// ---------------------------------------------------------------------
print('\n=== Consulta 1: evento mas economico por categoria y macro-region ===');
db.eventos_catalogo.aggregate([
  { $match: { estado: 'PUBLICADO',
              'fechas.inicio': { $gte: ISODate('2026-12-01T00:00:00Z'), $lt: ISODate('2027-02-01T00:00:00Z') } } },
  { $addFields: { precio_desde: { $min: '$zonas.precio' } } },
  { $sort: { precio_desde: 1 } },
  { $group: { _id: { categoria: '$categoria', macro_region: '$recinto.macro_region' },
              evento: { $first: '$nombre' }, precio_desde: { $first: '$precio_desde' },
              fecha: { $first: '$fechas.inicio' }, eventos_en_grupo: { $sum: 1 } } },
  { $sort: { '_id.macro_region': 1, '_id.categoria': 1 } }
]).forEach(printjson);

// ---------------------------------------------------------------------
// Consulta 2 - Integrante 2: GUTIERREZ MENDOZA, ANGIE CELESTE
// Pregunta: Que organizadores tienen mejor reputacion segun las resenas
// VERIFICADAS (asistentes que si ingresaron) y cual es su resena mas util?
// ---------------------------------------------------------------------
print('\n=== Consulta 2: reputacion de organizadores con resenas verificadas ===');
db.resenas_evento.aggregate([
  { $match: { verificada: true, id_evento: { $lte: 400 } } },
  { $lookup: { from: 'eventos_catalogo', localField: 'id_evento', foreignField: '_id', as: 'ev' } },
  { $unwind: '$ev' },
  { $sort: { votos_utiles: -1 } },
  { $group: { _id: '$ev.organizador.nombre',
              resenas: { $sum: 1 },
              calificacion_promedio: { $avg: '$calificacion' },
              cinco_estrellas: { $sum: { $cond: [{ $eq: ['$calificacion', 5] }, 1, 0] } },
              resena_mas_util: { $first: { comentario: '$comentario', votos: '$votos_utiles' } } } },
  { $project: { resenas: 1, cinco_estrellas: 1, resena_mas_util: 1,
                calificacion_promedio: { $round: ['$calificacion_promedio', 2] },
                pct_cinco_estrellas: { $round: [{ $multiply: [{ $divide: ['$cinco_estrellas', '$resenas'] }, 100] }, 1] } } },
  { $sort: { calificacion_promedio: -1, resenas: -1 } }
]).forEach(printjson);

// ---------------------------------------------------------------------
// Consulta 3 - Integrante 3: PAICO LAZARO, SAMUEL JESUS
// Pregunta: En que puertas y franjas de 15 minutos se concentran los
// rechazos de QR (posible reventa o capturas de pantalla) por evento?
// ---------------------------------------------------------------------
print('\n=== Consulta 3: franjas de 15 min con mas rechazos de QR por puerta ===');
db.telemetria_puerta.aggregate([
  { $match: { id_evento: { $lte: 40 }, resultado: { $in: ['DUPLICADO', 'QR_VENCIDO'] } } },
  { $group: { _id: { evento: '$id_evento', puerta: '$id_puerta',
                     franja: { $dateTrunc: { date: '$fecha_hora', unit: 'minute', binSize: 15, timezone: 'America/Lima' } } },
              rechazos: { $sum: 1 },
              duplicados: { $sum: { $cond: [{ $eq: ['$resultado', 'DUPLICADO'] }, 1, 0] } },
              dispositivos: { $addToSet: '$id_dispositivo' } } },
  { $sort: { rechazos: -1, '_id.franja': 1 } },
  { $limit: 10 },
  { $project: { _id: 0, evento: '$_id.evento', puerta: '$_id.puerta',
                franja_lima: { $dateToString: { date: '$_id.franja', format: '%Y-%m-%d %H:%M', timezone: 'America/Lima' } },
                rechazos: 1, duplicados: 1, dispositivos: 1 } }
]).forEach(printjson);

// ---------------------------------------------------------------------
// Consulta 4 - Integrante 4: CURI MAYTA, CARSON JOSE
// Pregunta: Que categorias prefieren los asistentes de cada macro-region
// y rango de edad, y cuanto gastan en promedio? (segmentacion de marketing)
// ---------------------------------------------------------------------
print('\n=== Consulta 4: preferencias y gasto por macro-region y rango de edad ===');
db.perfiles_asistente.aggregate([
  { $match: { _id: { $lte: 400 } } },
  { $addFields: { gasto_total: { $sum: '$historial.gasto' } } },
  { $unwind: '$preferencias.categorias' },
  { $group: { _id: { macro_region: '$macro_region', rango_edad: '$rango_edad', categoria: '$preferencias.categorias' },
              asistentes: { $sum: 1 }, gasto_promedio: { $avg: '$gasto_total' } } },
  { $sort: { asistentes: -1 } },
  { $group: { _id: { macro_region: '$_id.macro_region', rango_edad: '$_id.rango_edad' },
              categoria_favorita: { $first: '$_id.categoria' }, asistentes: { $first: '$asistentes' },
              gasto_promedio: { $first: { $round: ['$gasto_promedio', 2] } } } },
  { $sort: { '_id.macro_region': 1, '_id.rango_edad': 1 } }
]).forEach(printjson);

// ---------------------------------------------------------------------
// Consulta complementaria (geoespacial): eventos publicados a menos de
// 50 km del usuario (Plaza San Martin, Lima). Usa el indice 2dsphere.
// ---------------------------------------------------------------------
print('\n=== Complementaria: eventos cercanos ($geoNear) ===');
db.eventos_catalogo.aggregate([
  { $geoNear: { near: { type: 'Point', coordinates: [-77.0365, -12.0513] },
                distanceField: 'distancia_m', maxDistance: 50000, query: { estado: 'PUBLICADO' }, spherical: true } },
  { $limit: 5 },
  { $project: { _id: 0, nombre: 1, recinto: '$recinto.nombre', distancia_km: { $round: [{ $divide: ['$distancia_m', 1000] }, 1] } } }
]).forEach(printjson);
