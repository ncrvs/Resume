<?php
/**
 * Проверка авторизации пользователя и безопасный запуск сессии.
 */

if (session_status() === PHP_SESSION_NONE) {
    $isHttps = !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off';
    // Флаг httponly=true защищает идентификатор сессии от чтения через JavaScript (XSS)
    session_set_cookie_params(0, '/', '', $isHttps, true);
    session_start();
}

if (!isset($_SESSION['user_id'])) {
    // Корректный относительный редирект и из корня, и из подпапок modules/*
    $scriptName = str_replace('\\', '/', $_SERVER['SCRIPT_NAME'] ?? '');
    $loginPath = (strpos($scriptName, '/modules/') !== false) ? '../../login.php' : 'login.php';
    header("Location: {$loginPath}");
    exit;
}
