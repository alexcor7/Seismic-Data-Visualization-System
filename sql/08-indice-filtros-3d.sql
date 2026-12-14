-- Mejora 1 · Índice de apoyo a los filtros de la vista 3D (magnitud, profundidad)
CREATE INDEX IF NOT EXISTS ix_sismos_magnitud_profundidad ON dim_sismos (magnitud, profundidad);
