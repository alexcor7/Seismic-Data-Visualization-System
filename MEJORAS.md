# Mejoras implementadas (tercer parcial) · Sismos

Base: el almacén `datawarehouse` del fork (319 592 sismos, 32 entidades, 196 576 filas en la tabla de hechos). Propuestas de origen: `propuestas-de-mejora` (segundo parcial), derivadas del trabajo futuro del artículo *Cuando México tiembla: la historia contada por los datos* (Villa Vargas, Hurtado Avilés y Climent Hernández, 2026, AZCATL 4(6), 28–33, https://doi.org/10.24275/AZC2026E1004).

## Cómo ejecutarlo
```bash
docker compose down -v          # los scripts de sql/ solo corren en un volumen vacío
docker compose up -d --build
# http://localhost/vista.html → botones «Sismos en 3D» y «Capas territoriales»
# Pruebas (necesita php y psql; ejemplo contra el puerto 5433 del contenedor):
POSTGRES_HOST=localhost POSTGRES_PORT=5433 PGHOST=localhost PGPORT=5433 PGUSER=postgres PGDATABASE=datawarehouse bash pruebas/mejoras.sh
```
Sin recrear el volumen: `docker compose exec -T db psql -U postgres -d datawarehouse < sql/06-capas-territoriales.sql` (y 07, 08).

## Mejora 1 · Visualización 3D (propuesta 1)
- **Limitación:** mapas y gráficas en 2D; no se ve la profundidad.
- **Cambio:** `src/vista3d.html` (Plotly: longitud = x, latitud = y, profundidad = z hacia abajo, magnitud = tamaño y color) + `src/api_sismos3d.php` (filtros fecha, magnitud, profundidad, estado, límite; parámetros preparados) + índice `sql/08-indice-filtros-3d.sql`.
- **Prueba:** `pruebas/mejoras.sh` (totales de la API = consultas directas, puntos dentro de los filtros, límite, intento de inyección → 0 filas, existe el índice).
- **Antes → después:** antes no había vista de profundidad ni API de filtros. El índice baja la consulta de los filtros de ≈ 19–21 ms (Parallel Seq Scan) a ≈ 1 ms (Bitmap Index Scan), ≈ 20×, a cambio de 9.9 MB de índice sobre una tabla de 36 MB (`evidencias/mejoras/antes-despues-indice-3d.txt`).
- **Límite:** la página 3D no pudo abrirse en un navegador durante las pruebas (el entorno de pruebas no alcanza el CDN de Plotly); la API que la alimenta sí está probada. Hay que revisar la vista en el navegador y guardar su captura.
- **Dato del almacén:** 115 897 sismos tienen `nombre_estado` vacío (epicentros en mar), así que el filtro por estado deja fuera esos sismos.

## Mejora 2 · Capas territoriales (propuesta 2)
- **Limitación:** población y economía son mapas separados; no hay catálogo de capas.
- **Cambio:** tablas `capa_territorial` y `capa_entidad`, vista `v_capa_por_entidad` y página `src/capas.php` (`sql/06-capas-territoriales.sql`). Solo se cargan 4 capas **derivables de datos que el almacén ya tiene**: población total, valor agregado censal, sismos registrados y magnitud máxima. No se inventaron capas geológicas ni de infraestructura; cuando exista la fuente se agrega una fila a `capa_territorial` y sus valores a `capa_entidad` sin cambiar el esquema.
- **Prueba:** 4 capas × 32 entidades; las sumas de cada capa coinciden con las tablas de origen (población 126 014 024; valor agregado 35 196 199.20; sismos 196 576 = filas de hechos); la entidad de mayor magnitud coincide con la consulta directa; un tipo de capa inválido se rechaza.
- **Antes → después:** antes no existían tablas de capas (la consulta de `information_schema` devolvía 0); después, `capas-consulta.txt` y la captura `capas-territoriales.png`.
- **Dato del almacén:** la tabla de hechos solo tiene sismos de 16 de las 32 entidades, por eso la capa «Sismos registrados» muestra 0 en las otras 16. `dim_economia` no comparte clave con `dim_zonas`, así que el enlace se hace por nombre sin acentos (32 pares únicos, comprobado).

## Mejora 3 · Alertas sísmicas (propuesta 3)
- **Limitación:** el almacén no guarda si un sismo tuvo alerta.
- **Cambio:** tabla `alerta_sismica` (N alertas por sismo; cada alerta pertenece a un sismo: `id_sismo NOT NULL` con FK; `nivel` y `estado_alerta` con CHECK; UNIQUE por sismo+fecha+fuente), vista `v_sismo_con_alerta` (LEFT JOIN) y plantilla `datos/alertas-plantilla.csv` (`sql/07-alertas-sismicas.sql`).
- **Prueba:** dentro de `BEGIN … ROLLBACK`: alerta válida aparece en la vista; los sismos sin alerta siguen apareciendo; sismo inexistente, nivel inválido y duplicado se rechazan; tras el ROLLBACK quedan 0 alertas.
- **Límite honesto:** no se cargó ninguna alerta real porque el repositorio no incluye una fuente oficial de alertas. Esta mejora entrega el modelo y su integridad, no datos. Para cargarlos: llenar la plantilla CSV con datos de la plataforma oficial y usar `\copy alerta_sismica(...) FROM ... CSV HEADER`.

## Ejercicio 3.4 · consultas analíticas
`analiticas/analiticas-sismos.sql` y su salida real en `analiticas/resultados.txt`: (A1) sismo más fuerte por década con `ROW_NUMBER`, (A2) sismos por año con acumulado y `LAG`, (A3) participación por entidad con `RANK` y `SUM() OVER ()`.
Comparación con el artículo: «más de 300 000 sismos desde 1900» → 319 592 (1900-01 a 2025-04-03; 2025 es un año parcial, por eso baja 24 335 contra 2024); los máximos por década incluyen el 1985-09-19 (M 8.1) y el 2017-09-07 (M 8.2), eventos conocidos. En A3, Oaxaca concentra 57.44 % y Guerrero 25.74 % de las filas de hechos. Pendiente de la persona: contrastar A3 con lo que muestra el mapa «Sismos en México» del dashboard (`std.php`).
