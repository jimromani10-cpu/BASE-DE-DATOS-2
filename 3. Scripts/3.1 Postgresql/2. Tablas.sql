-- =====================================================================
-- EventoPe | PostgreSQL 16 | 2. Tablas.sql
-- 10 tablas en el esquema eventope. La tabla transaccion_compra esta
-- FRAGMENTADA horizontalmente por macro_region (PARTITION BY LIST).
-- Ejecutar conectado a la base eventope:  psql -U postgres -d eventope -f "2. Tablas.sql"
-- =====================================================================
\set ON_ERROR_STOP on
SET search_path TO eventope, public;

-- 1) REGION: departamentos del Peru agrupados en macro-regiones
CREATE TABLE region (
  id_region    SMALLINT    PRIMARY KEY,
  nombre       VARCHAR(40) NOT NULL UNIQUE,
  macro_region VARCHAR(15) NOT NULL
               CHECK (macro_region IN ('LIMA','NORTE','SUR','CENTRO_ORIENTE'))
);
COMMENT ON TABLE region IS 'Departamentos y su macro-region (clave de fragmentacion)';

-- 2) USUARIO: asistente que compra entradas (datos personales protegidos)
CREATE TABLE usuario (
  id_usuario       BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nombres          VARCHAR(80)  NOT NULL,
  apellidos        VARCHAR(80)  NOT NULL,
  tipo_doc         CHAR(3)      NOT NULL DEFAULT 'DNI' CHECK (tipo_doc IN ('DNI','CE','PAS')),
  nro_doc          VARCHAR(15)  NOT NULL,
  email            VARCHAR(120) NOT NULL UNIQUE,
  telefono         VARCHAR(15),
  fecha_nacimiento DATE         NOT NULL,
  nse              CHAR(1)      CHECK (nse IN ('A','B','C','D','E')),
  id_region        SMALLINT     REFERENCES region(id_region),
  fecha_registro   TIMESTAMPTZ  NOT NULL DEFAULT now(),
  CONSTRAINT uq_usuario_documento UNIQUE (tipo_doc, nro_doc)
);
COMMENT ON TABLE usuario IS 'Asistentes registrados (datos FICTICIOS en este proyecto)';

-- 3) ORGANIZADOR_EVENTO: productora que publica eventos
CREATE TABLE organizador_evento (
  id_organizador   INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  ruc              CHAR(11)     NOT NULL UNIQUE,
  razon_social     VARCHAR(150) NOT NULL,
  nombre_comercial VARCHAR(100),
  email_contacto   VARCHAR(120) NOT NULL,
  telefono         VARCHAR(15),
  cuenta_cci       VARCHAR(20),
  estado           VARCHAR(10)  NOT NULL DEFAULT 'ACTIVO' CHECK (estado IN ('ACTIVO','INACTIVO')),
  fecha_alta       TIMESTAMPTZ  NOT NULL DEFAULT now()
);
COMMENT ON TABLE organizador_evento IS 'Productoras y organizadores de eventos';

-- 4) RECINTO: local donde se realiza el evento
CREATE TABLE recinto (
  id_recinto   INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nombre       VARCHAR(120) NOT NULL,
  direccion    VARCHAR(200) NOT NULL,
  id_region    SMALLINT     NOT NULL REFERENCES region(id_region),
  aforo_maximo INT          NOT NULL CHECK (aforo_maximo > 0),
  latitud      NUMERIC(9,6),
  longitud     NUMERIC(9,6)
);
COMMENT ON TABLE recinto IS 'Locales (estadios, teatros, coliseos)';

-- 5) EVENTO_CULTURAL
CREATE TABLE evento_cultural (
  id_evento      INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_organizador INT          NOT NULL REFERENCES organizador_evento(id_organizador),
  id_recinto     INT          NOT NULL REFERENCES recinto(id_recinto),
  nombre         VARCHAR(150) NOT NULL,
  categoria      VARCHAR(20)  NOT NULL
                 CHECK (categoria IN ('CONCIERTO','TEATRO','FESTIVAL','CULTURAL','OTRO')),
  descripcion    TEXT,
  fecha_inicio   TIMESTAMPTZ  NOT NULL,
  fecha_fin      TIMESTAMPTZ  NOT NULL,
  estado         VARCHAR(12)  NOT NULL DEFAULT 'BORRADOR'
                 CHECK (estado IN ('BORRADOR','PUBLICADO','AGOTADO','FINALIZADO','CANCELADO')),
  comision_pct   NUMERIC(4,2) NOT NULL DEFAULT 5.00 CHECK (comision_pct BETWEEN 3 AND 5),
  comision_asume CHAR(1)      NOT NULL DEFAULT 'C' CHECK (comision_asume IN ('O','C')),
  CONSTRAINT ck_evento_fechas CHECK (fecha_fin > fecha_inicio)
);
COMMENT ON TABLE evento_cultural IS 'Eventos publicados en la plataforma';

-- 6) ZONA_ENTRADA: zonas/precios y stock de cada evento
CREATE TABLE zona_entrada (
  id_zona          INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_evento        INT           NOT NULL REFERENCES evento_cultural(id_evento),
  nombre           VARCHAR(60)   NOT NULL,
  precio           NUMERIC(10,2) NOT NULL CHECK (precio >= 0),
  stock_total      INT           NOT NULL CHECK (stock_total > 0),
  stock_disponible INT           NOT NULL CHECK (stock_disponible >= 0),
  CONSTRAINT uq_zona_evento_nombre UNIQUE (id_evento, nombre),
  CONSTRAINT ck_zona_stock CHECK (stock_disponible <= stock_total)
);
COMMENT ON TABLE zona_entrada IS 'Zonas de un evento con precio y stock';

-- 7) TRANSACCION_COMPRA: tabla FRAGMENTADA por macro-region (LIST)
CREATE SEQUENCE seq_transaccion;

CREATE TABLE transaccion_compra (
  id_transaccion   BIGINT        NOT NULL DEFAULT nextval('eventope.seq_transaccion'),
  macro_region     VARCHAR(15)   NOT NULL
                   CHECK (macro_region IN ('LIMA','NORTE','SUR','CENTRO_ORIENTE')),
  id_usuario       BIGINT        NOT NULL REFERENCES usuario(id_usuario),
  id_evento        INT           NOT NULL REFERENCES evento_cultural(id_evento),
  fecha_compra     TIMESTAMPTZ   NOT NULL DEFAULT now(),
  cantidad         SMALLINT      NOT NULL CHECK (cantidad BETWEEN 1 AND 8),
  subtotal         NUMERIC(12,2) NOT NULL,
  comision         NUMERIC(12,2) NOT NULL,
  total            NUMERIC(12,2) NOT NULL,
  medio_pago       VARCHAR(15)   NOT NULL
                   CHECK (medio_pago IN ('TARJETA','YAPE','PLIN','PAGOEFECTIVO')),
  estado           VARCHAR(10)   NOT NULL DEFAULT 'PENDIENTE'
                   CHECK (estado IN ('PENDIENTE','PAGADA','ANULADA','RECHAZADA')),
  motivo_anulacion VARCHAR(200),
  CONSTRAINT pk_transaccion_compra PRIMARY KEY (id_transaccion, macro_region)
) PARTITION BY LIST (macro_region);
COMMENT ON TABLE transaccion_compra IS 'Compras de entradas. Fragmentada por macro_region';

CREATE TABLE transaccion_compra_lima    PARTITION OF transaccion_compra FOR VALUES IN ('LIMA');
CREATE TABLE transaccion_compra_norte   PARTITION OF transaccion_compra FOR VALUES IN ('NORTE');
CREATE TABLE transaccion_compra_sur     PARTITION OF transaccion_compra FOR VALUES IN ('SUR');
CREATE TABLE transaccion_compra_centro  PARTITION OF transaccion_compra FOR VALUES IN ('CENTRO_ORIENTE');
CREATE TABLE transaccion_compra_default PARTITION OF transaccion_compra DEFAULT;

-- 8) ENTRADA_DIGITAL: entrada nominativa emitida en cada compra
CREATE TABLE entrada_digital (
  id_entrada     UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  id_transaccion BIGINT      NOT NULL,
  macro_region   VARCHAR(15) NOT NULL,
  id_zona        INT         NOT NULL REFERENCES zona_entrada(id_zona),
  codigo_serie   VARCHAR(20) NOT NULL UNIQUE,
  titular_doc    VARCHAR(15),
  estado         VARCHAR(10) NOT NULL DEFAULT 'VALIDA' CHECK (estado IN ('VALIDA','USADA','ANULADA')),
  fecha_emision  TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT fk_entrada_transaccion FOREIGN KEY (id_transaccion, macro_region)
    REFERENCES transaccion_compra (id_transaccion, macro_region)
);
COMMENT ON TABLE entrada_digital IS 'Entradas digitales emitidas por cada compra';

-- 9) TICKET_QR_DINAMICO: semilla del QR rotativo (anti captura de pantalla)
CREATE TABLE ticket_qr_dinamico (
  id_entrada             UUID PRIMARY KEY REFERENCES entrada_digital(id_entrada),
  secreto                BYTEA       NOT NULL,
  algoritmo              VARCHAR(12) NOT NULL DEFAULT 'HMAC-SHA256',
  intervalo_rotacion_seg SMALLINT    NOT NULL DEFAULT 15 CHECK (intervalo_rotacion_seg BETWEEN 5 AND 60),
  version_clave          SMALLINT    NOT NULL DEFAULT 1,
  fecha_creacion         TIMESTAMPTZ NOT NULL DEFAULT now()
);
COMMENT ON TABLE ticket_qr_dinamico IS 'Secreto HMAC para generar el QR rotativo de cada entrada';

-- 10) CONTROL_ACCESO_PUERTA: bitacora de lecturas de QR en puerta
CREATE TABLE control_acceso_puerta (
  id_acceso      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_entrada     UUID        NOT NULL,   -- sin FK: tambien se registran codigos inexistentes
  id_evento      INT         NOT NULL REFERENCES evento_cultural(id_evento),
  id_puerta      VARCHAR(10) NOT NULL,
  id_dispositivo VARCHAR(30) NOT NULL,
  fecha_hora     TIMESTAMPTZ NOT NULL DEFAULT now(),
  resultado      VARCHAR(12) NOT NULL
                 CHECK (resultado IN ('VALIDO','QR_VENCIDO','DUPLICADO','ANULADA','NO_EXISTE'))
);
COMMENT ON TABLE control_acceso_puerta IS 'Lecturas de QR en puerta (anti-fraude)';

-- Verificacion
SELECT table_name
  FROM information_schema.tables
 WHERE table_schema = 'eventope' AND table_type = 'BASE TABLE'
 ORDER BY table_name;
