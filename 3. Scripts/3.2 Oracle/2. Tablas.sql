-- =====================================================================
-- EventoPe | Oracle 21c XE | 2. Tablas.sql
-- Esquema EVENTOPE_FIN: conciliacion, liquidacion, facturacion y pagos.
-- 9 tablas. Fragmentadas:
--   * ventas_conciliadas      -> PARTITION BY LIST (macro_region)
--   * comprobante_electronico -> PARTITION BY RANGE (fecha_emision) INTERVAL mensual
-- Ejecutar como EVENTOPE_FIN:
--   sqlplus eventope_fin/EventoPe_Fin2026@//localhost:1521/XEPDB1 @"2. Tablas.sql"
-- =====================================================================
SET ECHO ON
SET SQLBLANKLINES ON
SET DEFINE OFF
WHENEVER SQLERROR CONTINUE

-- Limpieza para re-ejecutar
BEGIN
  FOR t IN (SELECT table_name FROM user_tables
             WHERE table_name IN ('DEVOLUCION_VENTA','PAGO_LIQUIDACION','COMPROBANTE_ELECTRONICO',
                                  'VENTAS_CONCILIADAS','LIQUIDACION_ORGANIZADOR','EVENTO_FIN',
                                  'CUENTA_BANCARIA','ORGANIZADOR_FIN','PLAN_COMISION',
                                  'DEMO_INDICE_RESULTADO')) LOOP
    EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS PURGE';
  END LOOP;
  FOR s IN (SELECT sequence_name FROM user_sequences WHERE sequence_name = 'SEQ_CORR_F001') LOOP
    EXECUTE IMMEDIATE 'DROP SEQUENCE ' || s.sequence_name;
  END LOOP;
END;
/

WHENEVER SQLERROR EXIT FAILURE

-- 1) PLAN_COMISION: tramos de comision por volumen (3 % a 5 %)
CREATE TABLE plan_comision (
  id_plan     NUMBER(3)     CONSTRAINT pk_plan_comision PRIMARY KEY,
  nombre      VARCHAR2(40)  NOT NULL,
  monto_desde NUMBER(14,2)  NOT NULL,
  monto_hasta NUMBER(14,2),
  porcentaje  NUMBER(4,2)   NOT NULL,
  CONSTRAINT ck_plan_pct CHECK (porcentaje BETWEEN 3 AND 5)
);

-- 2) ORGANIZADOR_FIN: datos tributarios del organizador (mismo id que PostgreSQL)
CREATE TABLE organizador_fin (
  id_organizador    NUMBER(10)    CONSTRAINT pk_organizador_fin PRIMARY KEY,
  ruc               CHAR(11)      NOT NULL,
  razon_social      VARCHAR2(150) NOT NULL,
  email_facturacion VARCHAR2(120),
  estado            VARCHAR2(10)  DEFAULT 'ACTIVO' NOT NULL,
  fecha_alta        DATE          DEFAULT SYSDATE NOT NULL,
  CONSTRAINT uq_orgfin_ruc UNIQUE (ruc),
  CONSTRAINT ck_orgfin_estado CHECK (estado IN ('ACTIVO','INACTIVO'))
);

-- 3) CUENTA_BANCARIA: cuentas donde se abonan las liquidaciones
CREATE TABLE cuenta_bancaria (
  id_cuenta      NUMBER(10) GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_cuenta_bancaria PRIMARY KEY,
  id_organizador NUMBER(10)   NOT NULL CONSTRAINT fk_cuenta_org REFERENCES organizador_fin(id_organizador),
  banco          VARCHAR2(40) NOT NULL,
  cci            CHAR(20)     NOT NULL,
  moneda         CHAR(3)      DEFAULT 'PEN' NOT NULL,
  estado         VARCHAR2(10) DEFAULT 'ACTIVA' NOT NULL,
  fecha_registro DATE         DEFAULT SYSDATE NOT NULL,
  CONSTRAINT uq_cuenta_cci UNIQUE (cci),
  CONSTRAINT ck_cuenta_moneda CHECK (moneda IN ('PEN','USD')),
  CONSTRAINT ck_cuenta_estado CHECK (estado IN ('ACTIVA','INACTIVA'))
);

-- 4) EVENTO_FIN: evento a liquidar (copia financiera del evento de PostgreSQL)
CREATE TABLE evento_fin (
  id_evento          NUMBER(10)    CONSTRAINT pk_evento_fin PRIMARY KEY,
  id_organizador     NUMBER(10)    NOT NULL CONSTRAINT fk_evento_org REFERENCES organizador_fin(id_organizador),
  nombre             VARCHAR2(150) NOT NULL,
  fecha_evento       DATE          NOT NULL,
  macro_region       VARCHAR2(15)  NOT NULL,
  estado_liquidacion VARCHAR2(12)  DEFAULT 'PENDIENTE' NOT NULL,
  CONSTRAINT ck_evento_region CHECK (macro_region IN ('LIMA','NORTE','SUR','CENTRO_ORIENTE')),
  CONSTRAINT ck_evento_liq CHECK (estado_liquidacion IN ('PENDIENTE','LIQUIDADO'))
);

-- 5) LIQUIDACION_ORGANIZADOR: monto a pagar al organizador por evento
CREATE TABLE liquidacion_organizador (
  id_liquidacion   NUMBER(10) GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_liquidacion PRIMARY KEY,
  id_organizador   NUMBER(10)   NOT NULL CONSTRAINT fk_liq_org REFERENCES organizador_fin(id_organizador),
  id_evento        NUMBER(10)   NOT NULL CONSTRAINT fk_liq_evento REFERENCES evento_fin(id_evento),
  fecha_generacion DATE         DEFAULT SYSDATE NOT NULL,
  monto_bruto      NUMBER(14,2) NOT NULL,
  comision         NUMBER(14,2) NOT NULL,
  igv_comision     NUMBER(14,2) NOT NULL,
  monto_neto       NUMBER(14,2) NOT NULL,
  estado           VARCHAR2(10) DEFAULT 'GENERADA' NOT NULL,
  fecha_pago       DATE,
  CONSTRAINT ck_liq_estado CHECK (estado IN ('GENERADA','APROBADA','PAGADA','OBSERVADA'))
);

-- 6) VENTAS_CONCILIADAS: ventas pagadas cargadas por el ETL desde PostgreSQL
--    FRAGMENTADA por macro_region (LIST), cada fragmento en su tablespace
CREATE TABLE ventas_conciliadas (
  id_venta          NUMBER(12) GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_ventas_conciliadas PRIMARY KEY,
  id_transaccion_pg NUMBER(19)   NOT NULL,
  id_evento         NUMBER(10)   NOT NULL CONSTRAINT fk_venta_evento REFERENCES evento_fin(id_evento),
  id_organizador    NUMBER(10)   NOT NULL CONSTRAINT fk_venta_org REFERENCES organizador_fin(id_organizador),
  macro_region      VARCHAR2(15) NOT NULL,
  monto_bruto       NUMBER(12,2) NOT NULL,
  fecha_pago        TIMESTAMP    NOT NULL,
  id_liquidacion    NUMBER(10)   CONSTRAINT fk_venta_liq REFERENCES liquidacion_organizador(id_liquidacion),
  CONSTRAINT uq_venta_trx UNIQUE (id_transaccion_pg),
  CONSTRAINT ck_venta_monto CHECK (monto_bruto >= 0),
  CONSTRAINT ck_venta_region CHECK (macro_region IN ('LIMA','NORTE','SUR','CENTRO_ORIENTE'))
)
PARTITION BY LIST (macro_region) (
  PARTITION p_lima   VALUES ('LIMA')           TABLESPACE ts_eventope_lima,
  PARTITION p_norte  VALUES ('NORTE')          TABLESPACE ts_eventope_regiones,
  PARTITION p_sur    VALUES ('SUR')            TABLESPACE ts_eventope_regiones,
  PARTITION p_centro VALUES ('CENTRO_ORIENTE') TABLESPACE ts_eventope_regiones,
  PARTITION p_otros  VALUES (DEFAULT)          TABLESPACE ts_eventope_data
);

-- Correlativo de facturas serie F001 (sin saltos)
CREATE SEQUENCE seq_corr_f001 START WITH 1 INCREMENT BY 1 NOCACHE ORDER;

-- 7) COMPROBANTE_ELECTRONICO: factura por la comision del servicio
--    FRAGMENTADA por RANGE (fecha_emision) con INTERVAL mensual
CREATE TABLE comprobante_electronico (
  id_comprobante   NUMBER(12) GENERATED ALWAYS AS IDENTITY,
  fecha_emision    DATE         DEFAULT SYSDATE NOT NULL,
  tipo_comprobante CHAR(2)      NOT NULL,
  serie            CHAR(4)      NOT NULL,
  correlativo      NUMBER(8)    NOT NULL,
  id_organizador   NUMBER(10)   NOT NULL CONSTRAINT fk_comp_org REFERENCES organizador_fin(id_organizador),
  id_liquidacion   NUMBER(10)   CONSTRAINT fk_comp_liq REFERENCES liquidacion_organizador(id_liquidacion),
  base_imponible   NUMBER(14,2) NOT NULL,
  igv              NUMBER(14,2) NOT NULL,
  total            NUMBER(14,2) NOT NULL,
  estado_sunat     VARCHAR2(10) DEFAULT 'PENDIENTE' NOT NULL,
  CONSTRAINT pk_comprobante PRIMARY KEY (id_comprobante, fecha_emision),
  CONSTRAINT ck_comp_tipo CHECK (tipo_comprobante IN ('01','03')),
  CONSTRAINT ck_comp_sunat CHECK (estado_sunat IN ('PENDIENTE','ACEPTADO','RECHAZADO'))
)
PARTITION BY RANGE (fecha_emision)
INTERVAL (NUMTOYMINTERVAL(1, 'MONTH'))
( PARTITION p_hist VALUES LESS THAN (DATE '2026-01-01') );

-- 8) PAGO_LIQUIDACION: transferencia al organizador (una por liquidacion)
CREATE TABLE pago_liquidacion (
  id_pago        NUMBER(10) GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_pago_liquidacion PRIMARY KEY,
  id_liquidacion NUMBER(10)   NOT NULL CONSTRAINT fk_pago_liq REFERENCES liquidacion_organizador(id_liquidacion),
  id_cuenta      NUMBER(10)   NOT NULL CONSTRAINT fk_pago_cuenta REFERENCES cuenta_bancaria(id_cuenta),
  monto          NUMBER(14,2) NOT NULL,
  fecha_pago     DATE         DEFAULT SYSDATE NOT NULL,
  nro_operacion  VARCHAR2(20) NOT NULL,
  estado         VARCHAR2(10) DEFAULT 'PROCESADO' NOT NULL,
  CONSTRAINT uq_pago_liquidacion UNIQUE (id_liquidacion),
  CONSTRAINT uq_pago_operacion UNIQUE (nro_operacion),
  CONSTRAINT ck_pago_monto CHECK (monto > 0),
  CONSTRAINT ck_pago_estado CHECK (estado IN ('PROCESADO','RECHAZADO'))
);

-- 9) DEVOLUCION_VENTA: reembolsos que se descuentan de la liquidacion
CREATE TABLE devolucion_venta (
  id_devolucion    NUMBER(10) GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_devolucion_venta PRIMARY KEY,
  id_venta         NUMBER(12)    NOT NULL CONSTRAINT fk_dev_venta REFERENCES ventas_conciliadas(id_venta),
  monto            NUMBER(12,2)  NOT NULL,
  motivo           VARCHAR2(200) NOT NULL,
  fecha_devolucion DATE          DEFAULT SYSDATE NOT NULL,
  estado           VARCHAR2(10)  DEFAULT 'SOLICITADA' NOT NULL,
  CONSTRAINT ck_dev_monto CHECK (monto > 0),
  CONSTRAINT ck_dev_estado CHECK (estado IN ('SOLICITADA','APROBADA','RECHAZADA'))
);

-- Comentarios (diccionario en el catalogo)
COMMENT ON TABLE plan_comision           IS 'Tramos de comision por volumen (3 a 5 por ciento)';
COMMENT ON TABLE organizador_fin         IS 'Datos tributarios del organizador';
COMMENT ON TABLE cuenta_bancaria         IS 'Cuentas bancarias del organizador para abonos';
COMMENT ON TABLE evento_fin              IS 'Evento a liquidar (copia financiera del evento)';
COMMENT ON TABLE liquidacion_organizador IS 'Liquidacion por evento: bruto, comision, IGV y neto';
COMMENT ON TABLE ventas_conciliadas      IS 'Ventas pagadas cargadas por el ETL. Fragmentada por macro_region';
COMMENT ON TABLE comprobante_electronico IS 'Facturas por comision. Fragmentada por mes (RANGE INTERVAL)';
COMMENT ON TABLE pago_liquidacion        IS 'Transferencias realizadas al organizador';
COMMENT ON TABLE devolucion_venta        IS 'Reembolsos de ventas que reducen la liquidacion';

-- Verificacion: 9 tablas
SELECT table_name, partitioned, tablespace_name FROM user_tables ORDER BY table_name;
SELECT COUNT(*) AS total_tablas FROM user_tables;
