<?php
/**
 * Конфигурация подключения к MySQL через PDO.
 * Параметры читаются из переменных окружения с безопасными значениями по умолчанию для локальной разработки.
 */

$host = getenv('DB_HOST') ?: 'localhost';
$port = getenv('DB_PORT') ?: '3306';
$dbname = getenv('DB_NAME') ?: 'tattoo_salon';
$username = getenv('DB_USER') ?: 'root';
$password = getenv('DB_PASS') !== false ? getenv('DB_PASS') : '';

$dsn = "mysql:host={$host};port={$port};dbname={$dbname};charset=utf8mb4";

try {
    $pdo = new PDO($dsn, $username, $password, [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        // Отключаем эмуляцию подготовленных выражений для реальной защиты на стороне MySQL
        PDO::ATTR_EMULATE_PREPARES => false,
    ]);
} catch (PDOException $e) {
    // Не раскрываем детали ошибки БД пользователю — записываем в серверный лог
    error_log('Database connection failed: ' . $e->getMessage());
    http_response_code(500);
    die('Временная ошибка подключения к базе данных. Обратитесь к администратору.');
}
