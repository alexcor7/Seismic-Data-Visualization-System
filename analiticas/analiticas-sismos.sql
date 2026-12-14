-- Ejercicio 3.4 · tres consultas analíticas con función de ventana sobre el almacén Sismos (base datawarehouse).
-- Todas leen dim_sismos, dim_tiempo y la tabla de hechos; ninguna modifica datos.

-- A1 · ¿Cuál es el sismo más fuerte de cada década? (ROW_NUMBER por partición; el desempate es la fecha más antigua)
-- Se compara con el artículo: "cerca de 300 000 sismos desde 1900" y 125 años de actividad.
SELECT decada, id_sismo, fecha, magnitud, profundidad, nombre_estado
FROM (
    SELECT (t.anio / 10) * 10 AS decada, s.id_sismo, t.fecha, s.magnitud, s.profundidad, s.nombre_estado,
           row_number() OVER (PARTITION BY (t.anio / 10) * 10 ORDER BY s.magnitud DESC, t.fecha, s.id_sismo) AS n
    FROM dim_sismos s JOIN dim_tiempo t ON t.id_tiempo = s.id_sismo
) x
WHERE n = 1
ORDER BY decada;

-- A2 · Sismos por año, acumulado y cambio contra el año anterior (SUM OVER acumulada y LAG)
SELECT anio, sismos,
       sum(sismos) OVER (ORDER BY anio)                      AS acumulado,
       sismos - lag(sismos) OVER (ORDER BY anio)             AS cambio_vs_anio_anterior
FROM (SELECT t.anio, count(*) AS sismos FROM dim_tiempo t GROUP BY t.anio) y
ORDER BY anio DESC
LIMIT 12;

-- A3 · Por entidad (tabla de hechos): sismos, % del total y posición, y qué fracción son de magnitud ≥ 6 (RANK + SUM OVER ())
SELECT z.nom_ent AS entidad,
       count(*)                                                        AS sismos,
       round(100.0 * count(*) / sum(count(*)) OVER (), 2)              AS pct_del_total,
       rank() OVER (ORDER BY count(*) DESC)                            AS posicion,
       count(*) FILTER (WHERE s.magnitud >= 6)                         AS sismos_m6_o_mas
FROM fact_impacto_sismos_imputed f
JOIN dim_zonas z  ON z.id_zonas = f.id_zonas
JOIN dim_sismos s ON s.id_sismo = f.id_sismo
GROUP BY z.nom_ent
ORDER BY posicion
LIMIT 8;
