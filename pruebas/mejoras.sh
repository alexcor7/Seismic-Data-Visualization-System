#!/usr/bin/env bash
# Pruebas de las tres mejoras (tercer parcial). Termina con código ≠ 0 si cualquiera falla.
# Uso (desde la raíz del repo, con el contenedor arriba):  docker compose exec -T db bash -c 'cd /work && bash pruebas/mejoras.sh'  o, con psql local:
#   POSTGRES_HOST=localhost POSTGRES_PORT=5433 PGHOST=localhost PGPORT=5433 PGUSER=postgres PGDATABASE=datawarehouse bash pruebas/mejoras.sh
set -uo pipefail
cd "$(dirname "$0")/.."
Q() { psql -X -At -v ON_ERROR_STOP=1 "$@"; }
FALLAS=0
ok()  { echo "  ✔ $1"; }
mal() { echo "  ✘ $1 → $2"; FALLAS=$((FALLAS+1)); }
igual() { [ "$2" = "$3" ] && ok "$1 ($2)" || mal "$1" "esperado $3, obtenido $2"; }
api() { php -r 'parse_str($argv[1], $_GET); include "src/api_sismos3d.php";' "$1"; }

echo "══ Mejora 1 · vista 3D (api_sismos3d.php)"
igual "sin filtros: total = sismos del almacén" "$(api '' | php -r 'echo json_decode(stream_get_contents(STDIN))->total;')" "$(Q -c 'SELECT count(*) FROM dim_sismos')"
igual "mag_min=7.5: total = consulta directa" "$(api 'mag_min=7.5' | php -r 'echo json_decode(stream_get_contents(STDIN))->total;')" "$(Q -c 'SELECT count(*) FROM dim_sismos WHERE magnitud >= 7.5')"
igual "Oaxaca, prof ≤ 30, M ≥ 6, desde 2000: total = consulta directa" \
  "$(api 'estado=Oaxaca&prof_max=30&mag_min=6&desde=2000-01-01' | php -r 'echo json_decode(stream_get_contents(STDIN))->total;')" \
  "$(Q -c "SELECT count(*) FROM dim_sismos s JOIN dim_tiempo t ON t.id_tiempo=s.id_sismo WHERE s.nombre_estado='Oaxaca' AND s.profundidad<=30 AND s.magnitud>=6 AND t.fecha>='2000-01-01'")"
igual "todos los puntos devueltos respetan los filtros (fuera de rango = 0)" \
  "$(api 'mag_min=6&prof_min=10&prof_max=40&limite=500' | php -r '$d=json_decode(stream_get_contents(STDIN)); $m=0; foreach($d->puntos as $p) if($p->m<6||$p->z<10||$p->z>40) $m++; echo $m;')" "0"
igual "el límite se respeta (limite=7)" "$(api 'limite=7' | php -r 'echo json_decode(stream_get_contents(STDIN))->devueltos;')" "7"
igual "intento de inyección en estado devuelve 0 filas y no falla" "$(api "estado=x' OR 1=1--" | php -r 'echo json_decode(stream_get_contents(STDIN))->total;')" "0"
igual "el índice de los filtros existe" "$(Q -c "SELECT count(*) FROM pg_indexes WHERE indexname='ix_sismos_magnitud_profundidad'")" "1"

echo "══ Mejora 2 · capas territoriales"
igual "hay 4 capas" "$(Q -c 'SELECT count(*) FROM capa_territorial')" "4"
igual "cada capa tiene las 32 entidades" "$(Q -c 'SELECT count(*) FROM (SELECT id_capa FROM capa_entidad GROUP BY id_capa HAVING count(*) = 32) x')" "4"
igual "capa población: suma = suma de dim_zonas.pobtot" "$(Q -c "SELECT sum(valor)::bigint FROM capa_entidad JOIN capa_territorial USING (id_capa) WHERE nombre='Población total'")" "$(Q -c 'SELECT sum(pobtot) FROM dim_zonas')"
igual "capa economía: suma = suma de dim_economia.valor_agregado (el enlace por nombre no perdió ni duplicó entidades)" \
  "$(Q -c "SELECT round(sum(valor)::numeric,2) FROM capa_entidad JOIN capa_territorial USING (id_capa) WHERE nombre='Valor agregado censal bruto'")" "$(Q -c 'SELECT round(sum(valor_agregado)::numeric,2) FROM dim_economia')"
igual "capa sismos: suma = filas de la tabla de hechos" "$(Q -c "SELECT sum(valor)::bigint FROM capa_entidad JOIN capa_territorial USING (id_capa) WHERE nombre='Sismos registrados'")" "$(Q -c 'SELECT count(*) FROM fact_impacto_sismos_imputed')"
igual "capa magnitud máxima: la entidad con más magnitud coincide con la consulta directa" \
  "$(Q -c "SELECT entidad FROM v_capa_por_entidad WHERE capa='Magnitud máxima registrada' AND posicion=1 ORDER BY entidad LIMIT 1")" \
  "$(Q -c "SELECT z.nom_ent FROM fact_impacto_sismos_imputed f JOIN dim_sismos s USING (id_sismo) JOIN dim_zonas z USING (id_zonas) GROUP BY z.nom_ent ORDER BY max(s.magnitud) DESC, z.nom_ent LIMIT 1")"
igual "una capa no puede tener un tipo no permitido" "$(Q -c "BEGIN; INSERT INTO capa_territorial(nombre,tipo,unidad,fuente,fecha_actualizacion) VALUES ('x','marte','u','f',CURRENT_DATE); ROLLBACK;" 2>&1 | grep -c 'violates check constraint')" "1"
igual "capas.php responde y lista las entidades" "$(php -r '$_GET=["capa"=>"1"]; include "src/capas.php";' | grep -o '<tr><td class="n">' | wc -l)" "32"

echo "══ Mejora 3 · alertas sísmicas (todo dentro de BEGIN … ROLLBACK: no se deja ninguna alerta falsa)"
# los errores de las filas inválidas son esperados: psql sigue con el siguiente SAVEPOINT
SALIDA="$(Q -v ON_ERROR_STOP=0 <<'SQL' 2>&1
BEGIN;
INSERT INTO alerta_sismica (id_sismo, fecha_hora, region, nivel, fuente) VALUES (55, '1932-06-03 10:00', 'Jalisco', 'informativa', 'FILA DE PRUEBA');
SELECT 'ALERTA_OK:' || count(*) FROM v_sismo_con_alerta WHERE id_alerta IS NOT NULL;
SELECT 'SIN_ALERTA:' || count(*) FROM v_sismo_con_alerta WHERE id_alerta IS NULL;
SELECT 'VISTA_FILAS:' || count(*) FROM v_sismo_con_alerta;
SAVEPOINT a; INSERT INTO alerta_sismica (id_sismo, fecha_hora, nivel, fuente) VALUES (99999999, now(), 'publica', 'x');   ROLLBACK TO a;
SAVEPOINT b; INSERT INTO alerta_sismica (id_sismo, fecha_hora, nivel, fuente) VALUES (55, now(), 'roja', 'x');           ROLLBACK TO b;
SAVEPOINT c; INSERT INTO alerta_sismica (id_sismo, fecha_hora, region, nivel, fuente) VALUES (55, '1932-06-03 10:00', 'Jalisco', 'informativa', 'FILA DE PRUEBA'); ROLLBACK TO c;
ROLLBACK;
SELECT 'DESPUES:' || count(*) FROM alerta_sismica;
SQL
)"
igual "alerta válida: se inserta y aparece en la vista" "$(grep -c '^ALERTA_OK:1' <<<"$SALIDA")" "1"
igual "los sismos sin alerta siguen en la vista (LEFT JOIN): sin alerta = total − 1" "$(grep '^SIN_ALERTA:' <<<"$SALIDA" | cut -d: -f2)" "$(( $(Q -c 'SELECT count(*) FROM dim_sismos') - 1 ))"
igual "la vista tiene una fila por sismo (1 sismo con 1 alerta)" "$(grep '^VISTA_FILAS:' <<<"$SALIDA" | cut -d: -f2)" "$(Q -c 'SELECT count(*) FROM dim_sismos')"
igual "sismo inexistente rechazado por la clave foránea" "$(grep -c 'violates foreign key constraint' <<<"$SALIDA")" "1"
igual "nivel inválido rechazado por el CHECK" "$(grep -c 'violates check constraint' <<<"$SALIDA")" "1"
igual "alerta duplicada rechazada por UNIQUE" "$(grep -c 'violates unique constraint' <<<"$SALIDA")" "1"
igual "tras el ROLLBACK no queda ninguna alerta" "$(grep '^DESPUES:' <<<"$SALIDA" | cut -d: -f2)" "0"

echo
if [ $FALLAS -ne 0 ]; then echo "PRUEBAS DE MEJORAS: $FALLAS fallaron"; exit 1; fi
echo "PRUEBAS DE MEJORAS: todas pasaron"
