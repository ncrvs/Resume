<?php
/**
 * Хелперы для защиты HTML-форм от CSRF-атак (Cross-Site Request Forgery).
 */

if (session_status() === PHP_SESSION_NONE) {
    $isHttps = !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off';
    session_set_cookie_params(0, '/', '', $isHttps, true);
    session_start();
}

/**
 * Возвращает текущий CSRF-токен сессии (при необходимости генерирует новый).
 */
function csrf_token(): string
{
    if (empty($_SESSION['csrf_token'])) {
        $_SESSION['csrf_token'] = bin2hex(random_bytes(32));
    }
    return $_SESSION['csrf_token'];
}

/**
 * Возвращает готовое скрытое поле <input> с CSRF-токеном для вставки в HTML-форму.
 */
function csrf_field(): string
{
    $token = htmlspecialchars(csrf_token(), ENT_QUOTES, 'UTF-8');
    return '<input type="hidden" name="csrf_token" value="' . $token . '">';
}

/**
 * Проверяет переданный CSRF-токен методом, устойчивым к timing-атакам (hash_equals).
 */
function verify_csrf_token(?string $token): bool
{
    if (empty($_SESSION['csrf_token']) || !is_string($token) || $token === '') {
        return false;
    }
    return hash_equals($_SESSION['csrf_token'], $token);
}

/**
 * Обязательная проверка CSRF-токена в POST-обработчиках; при несовпадении возвращает 403.
 */
function require_csrf_token(): void
{
    $token = $_POST['csrf_token'] ?? null;
    if (!verify_csrf_token(is_string($token) ? $token : null)) {
        http_response_code(403);
        die('Ошибка безопасности: недействительный CSRF-токен. Обновите страницу и попробуйте снова.');
    }
}
