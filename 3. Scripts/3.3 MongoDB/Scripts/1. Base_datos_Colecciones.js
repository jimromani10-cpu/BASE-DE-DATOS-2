// =====================================================================
// Proyecto : EventoPe - Boletaje digital y anti-reventa
// Curso    : Base de Datos II - UTP 2026
// Motor    : MongoDB 7.0 (replica set rs0: mongo1, mongo2, mongo3)
// Archivo  : 1. Base_datos_Colecciones.js
// Ejecutar : mongosh "mongodb://admin:Admin_2026@mongo1:27017,mongo2:27017,mongo3:27017/?replicaSet=rs0&authSource=admin" "1. Base_datos_Colecciones.js"
// Base     : eventope_nosql  -> 4 colecciones con validacion $jsonSchema
// Nombres de colecciones y campos solo en ASCII (sin tildes ni enies).
// =====================================================================
db = db.getSiblingDB('eventope_nosql');
db.dropDatabase();

const MACRO = ['LIMA', 'NORTE', 'SUR', 'CENTRO_ORIENTE'];
const CATEGORIAS = ['CONCIERTO', 'TEATRO', 'FESTIVAL', 'CULTURAL', 'OTRO'];
const RESULTADOS = ['VALIDO', 'QR_VENCIDO', 'DUPLICADO', 'ANULADA', 'NO_EXISTE'];

// 1) eventos_catalogo: catalogo publico de eventos (documento embebido:
//    recinto, zonas, artistas y rating). Alta lectura, baja escritura.
db.createCollection('eventos_catalogo', {
  validator: { $jsonSchema: {
    bsonType: 'object',
    required: ['_id', 'nombre', 'categoria', 'organizador', 'recinto', 'fechas', 'zonas', 'estado', 'rating'],
    properties: {
      _id:       { bsonType: 'number', description: 'id_evento (mismo id que PostgreSQL)' },
      nombre:    { bsonType: 'string', maxLength: 150 },
      categoria: { enum: CATEGORIAS },
      descripcion: { bsonType: 'string' },
      organizador: { bsonType: 'object', required: ['id', 'nombre'],
                     properties: { id: { bsonType: 'number' }, nombre: { bsonType: 'string' } } },
      recinto: { bsonType: 'object', required: ['id', 'nombre', 'region', 'macro_region', 'ubicacion'],
                 properties: {
                   id: { bsonType: 'number' }, nombre: { bsonType: 'string' },
                   region: { bsonType: 'string' }, macro_region: { enum: MACRO },
                   aforo: { bsonType: 'number', minimum: 1 },
                   ubicacion: { bsonType: 'object', required: ['type', 'coordinates'],
                                properties: { type: { enum: ['Point'] },
                                              coordinates: { bsonType: 'array', minItems: 2, maxItems: 2 } } } } },
      fechas: { bsonType: 'object', required: ['inicio', 'fin'],
                properties: { inicio: { bsonType: 'date' }, fin: { bsonType: 'date' } } },
      zonas: { bsonType: 'array', minItems: 1,
               items: { bsonType: 'object', required: ['nombre', 'precio', 'stock_total'],
                        properties: { nombre: { bsonType: 'string' },
                                      precio: { bsonType: 'number', minimum: 0 },
                                      stock_total: { bsonType: 'number', minimum: 1 } } } },
      artistas:  { bsonType: 'array', items: { bsonType: 'string' } },
      etiquetas: { bsonType: 'array', items: { bsonType: 'string' } },
      estado:    { enum: ['PUBLICADO', 'AGOTADO', 'FINALIZADO', 'CANCELADO'] },
      rating:    { bsonType: 'object', required: ['promedio', 'total'],
                   properties: { promedio: { bsonType: 'number', minimum: 0, maximum: 5 },
                                 total: { bsonType: 'number', minimum: 0 } } }
    } } },
  validationLevel: 'strict', validationAction: 'error'
});

// 2) perfiles_asistente: preferencias y comportamiento SIN datos personales
//    (alias en lugar de nombre/DNI/email -> privacidad por diseno)
db.createCollection('perfiles_asistente', {
  validator: { $jsonSchema: {
    bsonType: 'object',
    required: ['_id', 'alias', 'rango_edad', 'macro_region', 'preferencias', 'creado'],
    properties: {
      _id:          { bsonType: 'number', description: 'id_usuario (mismo id que PostgreSQL)' },
      alias:        { bsonType: 'string', maxLength: 40 },
      rango_edad:   { enum: ['18-24', '25-34', '35-44', '45+'] },
      nse:          { enum: ['A', 'B', 'C', 'D', 'E'] },
      region:       { bsonType: 'string' },
      macro_region: { enum: MACRO },
      preferencias: { bsonType: 'object', required: ['categorias'],
                      properties: { categorias: { bsonType: 'array', items: { enum: CATEGORIAS } },
                                    artistas: { bsonType: 'array' },
                                    notificaciones: { bsonType: 'bool' } } },
      dispositivos: { bsonType: 'array' },
      historial:    { bsonType: 'array',
                      items: { bsonType: 'object', required: ['id_evento', 'fecha'],
                               properties: { id_evento: { bsonType: 'number' }, fecha: { bsonType: 'date' },
                                             gasto: { bsonType: 'number' } } } },
      creado:       { bsonType: 'date' }
    } } }
});

// 3) resenas_evento: opiniones y calificaciones de los asistentes
db.createCollection('resenas_evento', {
  validator: { $jsonSchema: {
    bsonType: 'object',
    required: ['id_evento', 'id_usuario', 'calificacion', 'fecha'],
    properties: {
      id_evento:    { bsonType: 'number' },
      id_usuario:   { bsonType: 'number' },
      calificacion: { bsonType: 'number', minimum: 1, maximum: 5 },
      comentario:   { bsonType: 'string', maxLength: 500 },
      fecha:        { bsonType: 'date' },
      votos_utiles: { bsonType: 'number', minimum: 0 },
      verificada:   { bsonType: 'bool', description: 'true si el usuario ingreso al evento' },
      macro_region: { enum: MACRO }
    } } }
});

// 4) telemetria_puerta: lecturas de QR de las tablets de puerta (alta escritura)
db.createCollection('telemetria_puerta', {
  validator: { $jsonSchema: {
    bsonType: 'object',
    required: ['id_evento', 'id_entrada', 'id_puerta', 'id_dispositivo', 'fecha_hora', 'resultado', 'macro_region'],
    properties: {
      id_evento:      { bsonType: 'number' },
      id_entrada:     { bsonType: 'string' },
      id_puerta:      { bsonType: 'string' },
      id_dispositivo: { bsonType: 'string' },
      fecha_hora:     { bsonType: 'date' },
      resultado:      { enum: RESULTADOS },
      latencia_ms:    { bsonType: 'number', minimum: 0 },
      bateria_pct:    { bsonType: 'number', minimum: 0, maximum: 100 },
      macro_region:   { enum: MACRO },
      app_version:    { bsonType: 'string' }
    } } }
});

// Verificacion
print('Colecciones creadas en ' + db.getName() + ':');
db.getCollectionInfos().forEach(c =>
  print('  - ' + c.name + '  (validacion: ' + (c.options.validator ? 'SI' : 'NO') + ')'));

// Prueba de la validacion: un documento invalido es rechazado
try {
  db.resenas_evento.insertOne({ id_evento: 1, id_usuario: 1, calificacion: 9, fecha: new Date() });
} catch (e) {
  print('Validacion OK -> documento rechazado: ' + (e.errmsg || e.message));
}
