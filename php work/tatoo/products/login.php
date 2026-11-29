<?php
require_once 'config.php';
require_once 'csrf.php';

if (isset($_SESSION['user_id'])) {
    header('Location: index.php');
    exit;
}

$error = '';
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    require_csrf_token();

    $username = trim((string)($_POST['username'] ?? ''));
    $password = (string)($_POST['password'] ?? '');

    if ($username === '' || $password === '') {
        $error = 'Введите логин и пароль.';
    } else {
        $stmt = $pdo->prepare('SELECT id, username, password FROM users WHERE username = ? LIMIT 1');
        $stmt->execute([$username]);
        $user = $stmt->fetch();

        // Проверяем хэш пароля через password_verify (bcrypt/argon2)
        if ($user && password_verify($password, $user['password'])) {
            // Защита от фиксации сессии (Session Fixation)
            session_regenerate_id(true);

            $_SESSION['user_id'] = (int)$user['id'];
            $_SESSION['username'] = $user['username'];

            $isHttps = !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off';
            // Флаг httponly=true защищает cookie от доступа из JS
            setcookie('last_user', $user['username'], time() + 3600, '/', '', $isHttps, true);

            header('Location: index.php');
            exit;
        } else {
            $error = 'Неверный логин или пароль!';
        }
    }
}
?>
<!DOCTYPE html>
<html lang="ru">
<head>
    <meta charset="UTF-8">
    <title>Вход в CRM тату-салона</title>
</head>
<body>
    <h2>Вход в систему</h2>
    <?php if ($error !== ''): ?>
        <p style="color:red;"><?= htmlspecialchars($error, ENT_QUOTES, 'UTF-8') ?></p>
    <?php endif; ?>
    <form method="post">
        <?= csrf_field() ?>
        Логин: <input type="text" name="username" required autocomplete="username"><br><br>
        Пароль: <input type="password" name="password" required autocomplete="current-password"><br><br>
        <button type="submit">Войти</button>
    </form>
</body>
</html>
