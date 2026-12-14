<?php
// Conexión PDO compartida por las mejoras del tercer parcial. Mismas variables de entorno que docker-compose.yml.
function conectar(): PDO {
    $host = getenv('POSTGRES_HOST') ?: 'db';
    $port = getenv('POSTGRES_PORT') ?: '5432';
    $db   = getenv('POSTGRES_DB')   ?: 'datawarehouse';
    $user = getenv('POSTGRES_USER') ?: 'postgres';
    $pass = getenv('POSTGRES_PASSWORD') ?: 'postgres';
    return new PDO("pgsql:host=$host;port=$port;dbname=$db", $user, $pass, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
}
