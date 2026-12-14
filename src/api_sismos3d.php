<?php
// Mejora 1 · API de la vista 3D: devuelve los sismos con longitud (x), latitud (y), profundidad (z) y magnitud.
// Filtros (todos opcionales): desde, hasta (fecha AAAA-MM-DD), mag_min, mag_max, prof_min, prof_max, estado, limite (1..20000, por omisión 5000).
// Los parámetros van como parámetros preparados (nunca concatenados) → sin inyección SQL.
header('Content-Type: application/json; charset=utf-8');
require __DIR__ . '/conexion.php';

function num(string $k): ?float { return (isset($_GET[$k]) && $_GET[$k] !== '' && is_numeric($_GET[$k])) ? (float)$_GET[$k] : null; }
function fecha(string $k): ?string { return (isset($_GET[$k]) && preg_match('/^\d{4}-\d{2}-\d{2}$/', $_GET[$k])) ? $_GET[$k] : null; }

$where = []; $p = [];
foreach ([['mag_min', 's.magnitud >= :mag_min'], ['mag_max', 's.magnitud <= :mag_max'], ['prof_min', 's.profundidad >= :prof_min'], ['prof_max', 's.profundidad <= :prof_max']] as [$k, $sql]) {
    if (($v = num($k)) !== null) { $where[] = $sql; $p[$k] = $v; }
}
foreach ([['desde', 't.fecha >= :desde'], ['hasta', 't.fecha <= :hasta']] as [$k, $sql]) {
    if (($v = fecha($k)) !== null) { $where[] = $sql; $p[$k] = $v; }
}
if (!empty($_GET['estado'])) { $where[] = 's.nombre_estado = :estado'; $p['estado'] = (string)$_GET['estado']; }
$limite = max(1, min(20000, (int)($_GET['limite'] ?? 5000)));
$cond = $where ? 'WHERE ' . implode(' AND ', $where) : '';
$from = 'FROM dim_sismos s JOIN dim_tiempo t ON t.id_tiempo = s.id_sismo';   // en este almacén id_tiempo = id_sismo (1:1, 319 592 filas)

try {
    $db = conectar();
    $st = $db->prepare("SELECT count(*) $from $cond"); $st->execute($p); $total = (int)$st->fetchColumn();
    $st = $db->prepare("SELECT s.id_sismo AS id, s.longitud AS x, s.latitud AS y, s.profundidad AS z, s.magnitud AS m, t.fecha, s.nombre_estado AS estado
                        $from $cond ORDER BY s.magnitud DESC, s.id_sismo LIMIT $limite");
    $st->execute($p);
    echo json_encode(['total' => $total, 'devueltos' => $st->rowCount(), 'puntos' => $st->fetchAll(PDO::FETCH_ASSOC)], JSON_UNESCAPED_UNICODE);
} catch (Throwable $e) {
    http_response_code(500); echo json_encode(['error' => 'No se pudo consultar la base de datos']);
}
