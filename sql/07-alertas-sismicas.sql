-- Mejora 3 · Alertas sísmicas asociadas a un sismo (propuesta 3 del segundo parcial)
-- Limitación: el almacén no guarda si un evento tuvo alerta. Cambio: entidad ALERTA_SISMICA (N alertas por sismo, 0..N según el EER:
-- un sismo puede no tener ninguna; cada alerta pertenece a exactamente un sismo → id_sismo NOT NULL + FK).
-- No se cargan alertas: no hay una fuente de datos incluida en el repositorio. Se entrega el esquema, la restricción de integridad,
-- una vista de consulta y una plantilla CSV para cargar datos reales de una plataforma oficial.
CREATE TABLE IF NOT EXISTS alerta_sismica (
    id_alerta     SERIAL PRIMARY KEY,
    id_sismo      INT          NOT NULL REFERENCES dim_sismos(id_sismo),
    fecha_hora    TIMESTAMP    NOT NULL,
    region        VARCHAR(100),
    nivel         VARCHAR(20)  NOT NULL CHECK (nivel IN ('preventiva', 'publica', 'informativa')),
    estado_alerta VARCHAR(20)  NOT NULL DEFAULT 'emitida' CHECK (estado_alerta IN ('emitida', 'cancelada', 'concluida')),
    fuente        VARCHAR(120) NOT NULL,
    UNIQUE (id_sismo, fecha_hora, fuente)
);
CREATE INDEX IF NOT EXISTS ix_alerta_sismo ON alerta_sismica (id_sismo);

-- Para un sismo: ¿tuvo alerta? (LEFT JOIN: los sismos sin alerta siguen apareciendo con NULL)
CREATE OR REPLACE VIEW v_sismo_con_alerta AS
SELECT s.id_sismo, s.magnitud, s.nombre_estado, a.id_alerta, a.fecha_hora AS alerta_fecha_hora, a.nivel, a.estado_alerta, a.fuente
FROM dim_sismos s LEFT JOIN alerta_sismica a USING (id_sismo);
