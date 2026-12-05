// =====================================================================
// EventoPe | MongoDB 7.0 | 5. Data.js
// IMPORTANTE: datos FICTICIOS. Los perfiles no guardan nombre, DNI ni email
// (solo alias), por lo que no hay datos personales en esta base.
// PARTE A: 400 documentos por coleccion principal (4 integrantes x 100).
// PARTE B: volumen adicional SOLO para la demostracion de indices.
// =====================================================================
db = db.getSiblingDB('eventope_nosql');

const MACRO = ['LIMA', 'NORTE', 'SUR', 'CENTRO_ORIENTE'];
const CATEG = ['CONCIERTO', 'TEATRO', 'FESTIVAL', 'CULTURAL', 'OTRO'];
const NOMBRES = ['Festival Rock', 'Noche de Teatro', 'Gran Concierto', 'Feria Cultural',
                 'Festival Andino', 'Stand Up Comedy', 'Orquesta Sinfonica', 'Festival Electronico'];
const CAT_EV  = ['CONCIERTO', 'TEATRO', 'CONCIERTO', 'CULTURAL', 'FESTIVAL', 'OTRO', 'CULTURAL', 'FESTIVAL'];
const ORGS = ['Andes', 'Pacifico', 'Inca', 'Selva', 'Costa', 'Sierra', 'Norte', 'Sur', 'Centro', 'Altiplano', 'Amazonia', 'Lomas'];
const ARTISTAS = ['Banda Los Andes', 'Grupo Costa Azul', 'DJ Pacifico', 'Orquesta Lima', 'Trio Selva',
                  'Coro Cusco', 'Compania Teatro Sur', 'Solista Norte', 'Ensamble Amazonia', 'Colectivo Urbano'];
// 12 recintos (mismos ids que PostgreSQL): [id, nombre, region, macro, aforo, lat, lng]
const RECINTOS = [
  [1, 'Arena Costa Verde', 'Lima', 'LIMA', 12000, -12.13, -77.03],
  [2, 'Teatro Central de Lima', 'Lima', 'LIMA', 1200, -12.046, -77.03],
  [3, 'Explanada del Callao', 'Callao', 'LIMA', 8000, -12.065, -77.15],
  [4, 'Coliseo La Libertad', 'La Libertad', 'NORTE', 5000, -8.109, -79.021],
  [5, 'Anfiteatro de Piura', 'Piura', 'NORTE', 3500, -5.194, -80.632],
  [6, 'Centro Cultural Chiclayo', 'Lambayeque', 'NORTE', 900, -6.771, -79.84],
  [7, 'Teatro Municipal Cusco', 'Cusco', 'SUR', 900, -13.517, -71.978],
  [8, 'Estadio Arequipa Norte', 'Arequipa', 'SUR', 15000, -16.398, -71.535],
  [9, 'Explanada Ica', 'Ica', 'SUR', 4000, -14.068, -75.728],
  [10, 'Anfiteatro Amazonas', 'Loreto', 'CENTRO_ORIENTE', 3000, -3.745, -73.247],
  [11, 'Coliseo Huancayo', 'Junin', 'CENTRO_ORIENTE', 6000, -12.065, -75.204],
  [12, 'Plaza Mayor Ayacucho', 'Ayacucho', 'CENTRO_ORIENTE', 2500, -13.16, -74.225]
];
const REGIONES = ['Lima', 'Callao', 'Piura', 'La Libertad', 'Lambayeque', 'Cusco', 'Arequipa', 'Ica', 'Loreto', 'Junin'];
const MACRO_DE = { 'Lima': 'LIMA', 'Callao': 'LIMA', 'Piura': 'NORTE', 'La Libertad': 'NORTE', 'Lambayeque': 'NORTE',
                   'Cusco': 'SUR', 'Arequipa': 'SUR', 'Ica': 'SUR', 'Loreto': 'CENTRO_ORIENTE', 'Junin': 'CENTRO_ORIENTE' };
const DIA = 24 * 3600 * 1000;

function evento(id, vigente) {
  const r = RECINTOS[(id - 1) % 12];
  const inicio = vigente
    ? new Date(Date.UTC(2026, 11, 16, 1, 0) + (id - 1) * 3 * DIA)          // 15/12/2026 20:00 Lima
    : new Date(Date.UTC(2026, 0, 6, 1, 0) + ((id * 7) % 330) * DIA);        // historicos 2026
  const base = 70 + (id % 5) * 10;
  return {
    _id: id,
    nombre: vigente ? NOMBRES[(id - 1) % 8] + ' ' + id : 'Evento historico ' + id,
    categoria: vigente ? CAT_EV[(id - 1) % 8] : CATEG[id % 5],
    descripcion: 'Evento de prueba ' + id + ' (datos ficticios)',
    organizador: { id: 1 + (id - 1) % 12, nombre: ORGS[(id - 1) % 12] + ' Producciones' },
    recinto: { id: r[0], nombre: r[1], region: r[2], macro_region: r[3], aforo: r[4],
               ubicacion: { type: 'Point', coordinates: [r[6], r[5]] } },
    fechas: { inicio: inicio, fin: new Date(inicio.getTime() + 3.5 * 3600 * 1000) },
    zonas: [ { nombre: 'VIP', precio: base + 180, stock_total: 300 },
             { nombre: 'PREFERENCIAL', precio: base + 80, stock_total: 800 },
             { nombre: 'GENERAL', precio: base, stock_total: 2000 } ],
    artistas: [ARTISTAS[id % 10], ARTISTAS[(id * 3) % 10]],
    etiquetas: [r[3].toLowerCase(), vigente ? 'proximo' : 'finalizado'],
    estado: vigente ? 'PUBLICADO' : 'FINALIZADO',
    rating: { promedio: 0, total: 0 },
    actualizado: new Date()
  };
}

function perfil(id, totalEventos, offsetEvento) {
  const region = REGIONES[id % 10];
  const hist = [];
  for (let k = 1; k <= 3; k++) {
    const ev = offsetEvento + ((id * k * 7919) % totalEventos);
    hist.push({ id_evento: ev, fecha: new Date(Date.UTC(2026, 0, 10) + ((id * k) % 300) * DIA), gasto: 70 + ((id * k) % 20) * 15 });
  }
  return {
    _id: id,
    alias: 'asistente' + id,
    rango_edad: ['18-24', '25-34', '35-44', '45+'][id % 4],
    nse: ['A', 'B', 'C', 'D', 'E'][id % 5],
    region: region,
    macro_region: MACRO_DE[region],
    preferencias: { categorias: [CATEG[id % 5], CATEG[(id + 2) % 5]],
                    artistas: [ARTISTAS[id % 10]], notificaciones: id % 3 !== 0 },
    dispositivos: [{ tipo: id % 2 ? 'ANDROID' : 'IOS', app_version: '2.4.' + (id % 3), ultimo_acceso: new Date() }],
    historial: hist,
    creado: new Date(Date.UTC(2025, 6, 1) + (id % 500) * DIA)
  };
}

const COMENTARIOS = ['Excelente evento', 'Muy buena organizacion', 'El ingreso fue rapido con el QR',
                     'Sonido regular', 'Volveria a ir', 'Mucha cola en la puerta', 'Precio justo', 'Gran ambiente'];

function insertarEnLotes(col, generador, desde, hasta, lote) {
  let buf = [];
  for (let i = desde; i <= hasta; i++) {
    buf.push(generador(i));
    if (buf.length === lote) { db.getCollection(col).insertMany(buf, { ordered: false }); buf = []; }
  }
  if (buf.length) db.getCollection(col).insertMany(buf, { ordered: false });
}

// =========================== PARTE A ================================
['eventos_catalogo', 'perfiles_asistente', 'resenas_evento', 'telemetria_puerta'].forEach(c => db.getCollection(c).deleteMany({}));

// 400 eventos: 40 vigentes (ids 1..40, iguales a PostgreSQL) + 360 historicos (41..400)
insertarEnLotes('eventos_catalogo', i => evento(i, i <= 40), 1, 400, 400);

// 400 perfiles de asistentes (ids 1..400, iguales a PostgreSQL); historial en eventos 41..400
insertarEnLotes('perfiles_asistente', i => perfil(i, 360, 41), 1, 400, 400);

// 400 resenas de eventos historicos
insertarEnLotes('resenas_evento', i => {
  const ev = 41 + (i * 13) % 360;
  const r = RECINTOS[(ev - 1) % 12];
  return { id_evento: ev, id_usuario: 1 + (i * 37) % 400, calificacion: [5, 4, 5, 3, 4, 5, 2, 4, 5, 1][i % 10],
           comentario: COMENTARIOS[i % 8], fecha: new Date(Date.UTC(2026, 1, 1) + (i % 290) * DIA),
           votos_utiles: (i * 11) % 40, verificada: i % 5 !== 0, macro_region: r[3] };
}, 1, 400, 400);

// Rating de cada evento calculado desde sus resenas
db.resenas_evento.aggregate([
  { $group: { _id: '$id_evento', promedio: { $avg: '$calificacion' }, total: { $sum: 1 } } }
]).forEach(g => db.eventos_catalogo.updateOne({ _id: g._id },
  { $set: { 'rating.promedio': Math.round(g.promedio * 100) / 100, 'rating.total': g.total } }));

// 400 lecturas de puerta de los eventos vigentes (70 % validas, 30 % rechazadas)
insertarEnLotes('telemetria_puerta', i => {
  const ev = 1 + (i % 40);
  const r = RECINTOS[(ev - 1) % 12];
  const inicio = Date.UTC(2026, 11, 16, 1, 0) + (ev - 1) * 3 * DIA;
  return { id_evento: ev, id_entrada: 'ENT-' + String(i).padStart(6, '0'), id_puerta: 'P-' + (1 + i % 3),
           id_dispositivo: 'TAB-' + String(i % 20).padStart(3, '0'),
           fecha_hora: new Date(inicio - 90 * 60000 + (i % 120) * 60000),
           resultado: ['VALIDO', 'VALIDO', 'VALIDO', 'VALIDO', 'VALIDO', 'VALIDO', 'VALIDO', 'DUPLICADO', 'QR_VENCIDO', 'QR_VENCIDO'][i % 10],
           latencia_ms: 20 + (i * 7) % 180, bateria_pct: 30 + (i * 3) % 70, macro_region: r[3], app_version: '2.4.' + (i % 3) };
}, 1, 400, 400);

print('=== PARTE A ===');
['eventos_catalogo', 'perfiles_asistente', 'resenas_evento', 'telemetria_puerta'].forEach(c =>
  print('  ' + c + ': ' + db.getCollection(c).countDocuments({})));

// =========================== PARTE B ================================
// Volumen SOLO para indices (ids altos para no mezclar con los de negocio)
print('Cargando PARTE B (volumen para indices)...');
insertarEnLotes('eventos_catalogo', i => evento(i, false), 100001, 150000, 5000);              // 50 000 eventos
insertarEnLotes('perfiles_asistente', i => perfil(i, 50000, 100001), 100001, 200000, 5000);     // 100 000 perfiles
insertarEnLotes('resenas_evento', i => ({                                                       // 100 000 resenas
  id_evento: 100001 + (i * 31) % 50000, id_usuario: 100001 + (i * 7) % 100000, calificacion: 1 + i % 5,
  comentario: COMENTARIOS[i % 8], fecha: new Date(Date.UTC(2026, 0, 1) + (i % 330) * DIA),
  votos_utiles: i % 25, verificada: i % 4 !== 0, macro_region: MACRO[i % 4] }), 1, 100000, 5000);
insertarEnLotes('telemetria_puerta', i => ({                                                    // 200 000 lecturas
  id_evento: 1 + i % 4, id_entrada: 'CARGA-' + ((i * 13) % 80000), id_puerta: 'P-' + (1 + i % 3),
  id_dispositivo: 'TAB-' + String(i % 20).padStart(3, '0'),
  fecha_hora: new Date(Date.UTC(2026, 11, 15, 23, 0) + (i % 28800) * 1000),
  resultado: (i % 10 === 7) ? 'DUPLICADO' : ((i % 10 >= 8) ? 'QR_VENCIDO' : 'VALIDO'),
  latencia_ms: 20 + i % 200, bateria_pct: 20 + i % 80, macro_region: MACRO[i % 4], app_version: '2.4.1' }), 1, 200000, 5000);

print('=== TOTAL ===');
['eventos_catalogo', 'perfiles_asistente', 'resenas_evento', 'telemetria_puerta'].forEach(c =>
  print('  ' + c + ': ' + db.getCollection(c).countDocuments({})));
