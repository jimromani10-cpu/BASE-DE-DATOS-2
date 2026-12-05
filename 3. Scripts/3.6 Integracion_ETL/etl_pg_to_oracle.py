# =====================================================================
# EventoPe | ETL incremental PostgreSQL (replica 2, solo lectura) -> Oracle
#   Origen : transaccion_compra PAGADA de eventos PUBLICADO (PostgreSQL, puerto 5434)
#   Destino: eventope_fin.ventas_conciliadas (Oracle XEPDB1, fragmentada por macro_region)
# Marca de agua: mayor id_transaccion_pg ya conciliado para eventos proximos.
# Usuarios de MINIMO PRIVILEGIO: analista_bi (PostgreSQL) y usr_etl_carga (Oracle).
# Ejecucion sin instalar Python en Windows: ver "Ejecutar_ETL.ps1".
# =====================================================================
import os
import time
import psycopg2
import oracledb

HOST = os.getenv("DB_HOST", "localhost")
PG = dict(host=HOST, port=5434, dbname="eventope", user="analista_bi", password="Analista_2026")
ORA = dict(user="usr_etl_carga", password="Etl_Carga2026", dsn=f"{HOST}:1521/XEPDB1")

SQL_MARCA = """
  SELECT NVL(MAX(v.id_transaccion_pg), 0)
    FROM eventope_fin.ventas_conciliadas v
    JOIN eventope_fin.evento_fin e ON e.id_evento = v.id_evento
   WHERE e.fecha_evento >= TRUNC(SYSDATE)          -- solo eventos proximos (no historicos)
"""
SQL_PG = """
  SELECT t.id_transaccion, t.id_evento, e.id_organizador, t.macro_region, t.subtotal,
         (t.fecha_compra AT TIME ZONE 'America/Lima')::timestamp
    FROM eventope.transaccion_compra t
    JOIN eventope.evento_cultural e ON e.id_evento = t.id_evento
   WHERE t.estado = 'PAGADA'
     AND e.estado = 'PUBLICADO'
     AND t.id_transaccion > %s
   ORDER BY t.id_transaccion
"""
SQL_EVENTOS_PG = """
  SELECT e.id_evento, e.id_organizador, e.nombre, (e.fecha_inicio AT TIME ZONE 'America/Lima')::date,
         r.macro_region
    FROM eventope.evento_cultural e
    JOIN eventope.recinto rc ON rc.id_recinto = e.id_recinto
    JOIN eventope.region  r  ON r.id_region  = rc.id_region
   WHERE e.estado = 'PUBLICADO'
"""
SQL_EVENTO_ORA = """
  INSERT INTO eventope_fin.evento_fin (id_evento, id_organizador, nombre, fecha_evento, macro_region)
  SELECT :id_ev, :id_org, :nombre, :fecha, :region FROM dual
   WHERE NOT EXISTS (SELECT 1 FROM eventope_fin.evento_fin WHERE id_evento = :id_ev)
"""
SQL_ORA = """
  INSERT INTO eventope_fin.ventas_conciliadas
         (id_transaccion_pg, id_evento, id_organizador, macro_region, monto_bruto, fecha_pago)
  VALUES (:1, :2, :3, :4, :5, :6)
"""


def main():
    t0 = time.time()
    ora = oracledb.connect(**ORA)
    cur_o = ora.cursor()
    pg = psycopg2.connect(**PG)

    # 1) Dimension: eventos publicados que aun no existen en Oracle
    with pg.cursor() as c:
        c.execute(SQL_EVENTOS_PG)
        eventos = [dict(id_ev=r[0], id_org=r[1], nombre=r[2], fecha=r[3], region=r[4]) for r in c.fetchall()]
    cur_o.executemany(SQL_EVENTO_ORA, eventos, batcherrors=True)
    ora.commit()
    print(f"Eventos verificados en evento_fin: {len(eventos)}")

    # 2) Hechos: ventas nuevas desde la marca de agua
    cur_o.execute(SQL_MARCA)
    marca = cur_o.fetchone()[0]
    total, rechazadas = 0, 0
    por_fragmento = {}                                 # cargadas en ESTA ejecucion
    with pg.cursor(name="cursor_servidor") as cur_p:   # cursor del lado servidor (poca memoria)
        cur_p.execute(SQL_PG, (marca,))
        while True:
            lote = cur_p.fetchmany(5000)
            if not lote:
                break
            cur_o.executemany(SQL_ORA, lote, batcherrors=True)
            errores = cur_o.getbatcherrors()           # p.ej. duplicados (uq_venta_trx)
            rechazadas += len(errores)
            malas = {e.offset for e in errores}
            for i, fila in enumerate(lote):
                if i not in malas:
                    reg = por_fragmento.setdefault(fila[3], [0, 0])
                    reg[0] += 1
                    reg[1] += float(fila[4])
            ora.commit()
            total += len(lote) - len(errores)

    print(f"Marca de agua inicial: id_transaccion > {marca}")
    print(f"Ventas cargadas: {total} | rechazadas (duplicadas/invalidas): {rechazadas}")
    print("Cargadas en esta ejecucion, por fragmento (macro_region):")
    if not por_fragmento:
        print("  (ninguna: no hay ventas nuevas despues de la marca de agua)")
    for reg in sorted(por_fragmento):
        print(f"  fragmento {reg:<15} ventas={por_fragmento[reg][0]:<6} monto={por_fragmento[reg][1]:.2f}")
    cur_o.execute("""SELECT macro_region, COUNT(*) FROM eventope_fin.ventas_conciliadas
                      GROUP BY macro_region ORDER BY 1""")
    print("Total en ventas_conciliadas por fragmento (incluye datos de prueba de Oracle):")
    for fila in cur_o:
        print(f"  {fila[0]:<15} filas={fila[1]}")
    print(f"Duracion: {time.time() - t0:.2f} s")
    pg.close()
    ora.close()


if __name__ == "__main__":
    main()
