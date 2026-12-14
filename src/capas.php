<?php
// Mejora 2 · Capas territoriales: elegir una capa y ver las entidades ordenadas por su valor junto al número de sismos.
require __DIR__ . '/conexion.php';
$db = conectar();
$capas = $db->query('SELECT id_capa, nombre, tipo, unidad, fuente, fecha_actualizacion FROM capa_territorial ORDER BY id_capa')->fetchAll(PDO::FETCH_ASSOC);
$id = isset($_GET['capa']) ? (int)$_GET['capa'] : ($capas[0]['id_capa'] ?? 0);
$capa = null; foreach ($capas as $c) if ($c['id_capa'] == $id) $capa = $c;
$filas = [];
if ($capa) {
    $st = $db->prepare("SELECT v.posicion, v.entidad, v.valor, s.valor AS sismos
                        FROM v_capa_por_entidad v
                        JOIN capa_entidad s ON s.id_zonas = v.id_zonas AND s.id_capa = (SELECT id_capa FROM capa_territorial WHERE nombre = 'Sismos registrados')
                        WHERE v.id_capa = :id ORDER BY v.posicion, v.entidad");
    $st->execute(['id' => $id]); $filas = $st->fetchAll(PDO::FETCH_ASSOC);
}
function h($s) { return htmlspecialchars((string)$s, ENT_QUOTES, 'UTF-8'); }
?><!DOCTYPE html>
<html lang="es"><head><meta charset="UTF-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Capas territoriales</title>
<style>body{font-family:system-ui,sans-serif;margin:16px;max-width:900px}table{border-collapse:collapse;width:100%}td,th{border-bottom:1px solid #ddd;padding:4px 8px;text-align:left}td.n,th.n{text-align:right}small{color:#555}</style></head><body>
<h1>Capas territoriales</h1>
<form method="get"><label>Capa: <select name="capa" onchange="this.form.submit()">
<?php foreach ($capas as $c): ?><option value="<?= (int)$c['id_capa'] ?>" <?= $c['id_capa'] == $id ? 'selected' : '' ?>><?= h($c['nombre']) ?> (<?= h($c['tipo']) ?>)</option><?php endforeach; ?>
</select></label></form>
<?php if ($capa): ?>
<p><small>Fuente: <?= h($capa['fuente']) ?> · actualizada: <?= h($capa['fecha_actualizacion']) ?> · unidad: <?= h($capa['unidad']) ?></small></p>
<table><tr><th class="n">#</th><th>Entidad</th><th class="n"><?= h($capa['nombre']) ?></th><th class="n">Sismos registrados</th></tr>
<?php foreach ($filas as $f): ?><tr><td class="n"><?= (int)$f['posicion'] ?></td><td><?= h($f['entidad']) ?></td><td class="n"><?= number_format((float)$f['valor'], 2) ?></td><td class="n"><?= number_format((float)$f['sismos']) ?></td></tr><?php endforeach; ?>
</table><?php endif; ?>
<p><a href="vista.html">← Volver al dashboard</a></p></body></html>
