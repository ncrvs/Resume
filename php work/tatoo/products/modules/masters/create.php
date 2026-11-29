<?php
require_once '../../config.php';
require_once '../../auth.php';
require_once '../../csrf.php';

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    require_csrf_token();

    $stmt = $pdo->prepare('INSERT INTO masters (full_name, specialization, phone) VALUES (?, ?, ?)');
    $stmt->execute([
        trim((string)($_POST['full_name'] ?? '')),
        trim((string)($_POST['specialization'] ?? '')),
        trim((string)($_POST['phone'] ?? '')),
    ]);
    header('Location: index.php');
    exit;
}
?>
<!DOCTYPE html>
<html lang="ru">
<head><meta charset="UTF-8"><title>Добавить мастера</title></head>
<body>
    <h1>Новый мастер</h1>
    <form method="post">
        <?= csrf_field() ?>
        Имя: <input type="text" name="full_name" required><br><br>
        Специализация: <input type="text" name="specialization"><br><br>
        Телефон: <input type="text" name="phone"><br><br>
        <button type="submit">Сохранить</button>
    </form>
    <a href="index.php">Назад</a>
</body>
</html>
