-- Mejora 2 · Capas territoriales consultables (propuesta 2 del segundo parcial)
-- Limitación: el sistema solo muestra población (dim_zonas) y economía (dim_economia) como mapas separados, sin un catálogo
-- que permita elegir una capa y analizarla junto a los sismos.
-- Cambio: catálogo CAPA_TERRITORIAL + valores por entidad (CAPA_ENTIDAD). Solo se cargan capas que SE PUEDEN DERIVAR de datos que el
-- almacén ya tiene (INEGI CPV 2020, Censos Económicos y el propio catálogo de sismos). No se inventan capas geológicas ni de infraestructura:
-- cuando exista la fuente, se agrega una fila a capa_territorial y sus valores a capa_entidad sin cambiar el esquema.
CREATE TABLE IF NOT EXISTS capa_territorial (
    id_capa             SERIAL PRIMARY KEY,
    nombre              VARCHAR(100) NOT NULL UNIQUE,
    tipo                VARCHAR(30)  NOT NULL CHECK (tipo IN ('poblacion', 'economia', 'sismicidad', 'geologia', 'infraestructura', 'otra')),
    unidad              VARCHAR(40)  NOT NULL,
    descripcion         TEXT,
    fuente              VARCHAR(200) NOT NULL,
    fecha_actualizacion DATE         NOT NULL
);
CREATE TABLE IF NOT EXISTS capa_entidad (
    id_capa   INT NOT NULL REFERENCES capa_territorial(id_capa) ON DELETE CASCADE,
    id_zonas  INT NOT NULL REFERENCES dim_zonas(id_zonas),
    valor     DOUBLE PRECISION NOT NULL,
    PRIMARY KEY (id_capa, id_zonas)
);
CREATE INDEX IF NOT EXISTS ix_capa_entidad_zonas ON capa_entidad (id_zonas);

-- Capas derivadas (idempotente: se vuelven a calcular completas)
DELETE FROM capa_entidad;
DELETE FROM capa_territorial;
INSERT INTO capa_territorial (nombre, tipo, unidad, descripcion, fuente, fecha_actualizacion) VALUES
 ('Población total',            'poblacion',  'habitantes',  'Población total por entidad federativa.',                           'INEGI, Censo de Población y Vivienda 2020 (dim_zonas.pobtot)', DATE '2020-03-15'),
 ('Valor agregado censal bruto','economia',   'millones de pesos (según la fuente)', 'Valor agregado censal bruto por entidad.',  'INEGI, Censos Económicos (dim_economia.valor_agregado)',       DATE '2019-12-31'),
 ('Sismos registrados',         'sismicidad', 'sismos',      'Número de sismos del catálogo asociados a cada entidad en la tabla de hechos.', 'SSN vía fact_impacto_sismos_imputed',               CURRENT_DATE),
 ('Magnitud máxima registrada', 'sismicidad', 'magnitud',    'Mayor magnitud asociada a cada entidad en la tabla de hechos.',      'SSN vía fact_impacto_sismos_imputed + dim_sismos',            CURRENT_DATE);

INSERT INTO capa_entidad (id_capa, id_zonas, valor)
SELECT c.id_capa, z.id_zonas, z.pobtot FROM capa_territorial c, dim_zonas z WHERE c.nombre = 'Población total';

-- dim_economia no comparte clave con dim_zonas (su "entidad" no es el código INEGI); se enlazan por nombre sin acentos
-- ("Querétaro de Arteaga" ↔ "Queretaro"). La unión da 32 pares únicos (comprobado en pruebas/mejoras.sh).
INSERT INTO capa_entidad (id_capa, id_zonas, valor)
SELECT c.id_capa, z.id_zonas, e.valor_agregado
FROM capa_territorial c
JOIN dim_zonas z ON TRUE
JOIN dim_economia e ON translate(lower(e.nombre_entidad), 'áéíóú', 'aeiou') = translate(lower(z.nom_ent), 'áéíóú', 'aeiou')
                    OR translate(lower(e.nombre_entidad), 'áéíóú', 'aeiou') LIKE translate(lower(z.nom_ent), 'áéíóú', 'aeiou') || ' de %'
WHERE c.nombre = 'Valor agregado censal bruto';

INSERT INTO capa_entidad (id_capa, id_zonas, valor)
SELECT c.id_capa, z.id_zonas, count(f.id_sismo)
FROM capa_territorial c CROSS JOIN dim_zonas z
LEFT JOIN fact_impacto_sismos_imputed f ON f.id_zonas = z.id_zonas
WHERE c.nombre = 'Sismos registrados' GROUP BY c.id_capa, z.id_zonas;

INSERT INTO capa_entidad (id_capa, id_zonas, valor)
SELECT c.id_capa, z.id_zonas, COALESCE(max(s.magnitud), 0)
FROM capa_territorial c CROSS JOIN dim_zonas z
LEFT JOIN fact_impacto_sismos_imputed f ON f.id_zonas = z.id_zonas
LEFT JOIN dim_sismos s ON s.id_sismo = f.id_sismo
WHERE c.nombre = 'Magnitud máxima registrada' GROUP BY c.id_capa, z.id_zonas;

-- Vista de consulta: una fila por (entidad, capa) con el valor y la posición (rango) de la entidad dentro de esa capa
CREATE OR REPLACE VIEW v_capa_por_entidad AS
SELECT c.id_capa, c.nombre AS capa, c.tipo, c.unidad, z.id_zonas, z.nom_ent AS entidad, ce.valor,
       rank() OVER (PARTITION BY c.id_capa ORDER BY ce.valor DESC) AS posicion
FROM capa_entidad ce
JOIN capa_territorial c USING (id_capa)
JOIN dim_zonas z USING (id_zonas);
