<?php
require_once '../../config.php';
require_once '../../auth.php';
require_once '../../csrf.php';

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    require_csrf_token();

    $stmt = $pdo->prepare('INSERT INTO services (name, price, duration_minutes) VALUES (?, ?, ?)');
    $stmt->execute([
        trim((string)($_POST['name'] ?? '')),
        (float)($_POST['price'] ?? 0),
        (int)($_POST['duration_minutes'] ?? 0),
    ]);
    header('Location: index.php');
    exit;
}
?>
<!DOCTYPE html>
<html lang="ru">
<head><meta charset="UTF-8"><title>Добавить услугу</title></head>
<body>
    <h1>Новая услуга</h1>
    <form method="post">
        <?= csrf_field() ?>
        Название: <input type="text" name="name" required><br><br>
        Цена: <input type="number" step="0.01" min="0" name="price" required><br><br>
        Длительность (мин): <input type="number" min="1" name="duration_minutes" required><br><br>
        <button type="submit">Сохранить</button>
    </form>
    <a href="index.php">Назад</a>
</body>
</html>
