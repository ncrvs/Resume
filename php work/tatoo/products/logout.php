<?php
/**
 * Безопасный выход из системы: полная очистка сессии и удаление cookie.
 */

if (session_status() === PHP_SESSION_NONE) {
    $isHttps = !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off';
    session_set_cookie_params(0, '/', '', $isHttps, true);
    session_start();
}

// Очищаем все данные текущей сессии
$_SESSION = [];

// Удаляем cookie идентификатора сессии в браузере
if (ini_get('session.use_cookies')) {
    $params = session_get_cookie_params();
    setcookie(
        session_name(),
        '',
        time() - 42000,
        $params['path'],
        $params['domain'],
        $params['secure'],
        $params['httponly']
    );
}

session_destroy();

$isHttps = !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off';
setcookie('last_user', '', time() - 3600, '/', '', $isHttps, true);

header('Location: login.php');
exit;
