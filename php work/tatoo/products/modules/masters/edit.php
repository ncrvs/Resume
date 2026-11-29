<?php
require_once '../../config.php';
require_once '../../auth.php';
require_once '../../csrf.php';

$id = filter_input(INPUT_GET, 'id', FILTER_VALIDATE_INT);
if (!$id) {
    http_response_code(400);
    die('Некорректный ID');
}

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    require_csrf_token();

    $stmt = $pdo->prepare('UPDATE masters SET full_name = ?, specialization = ?, phone = ? WHERE id = ?');
    $stmt->execute([
        trim((string)($_POST['full_name'] ?? '')),
        trim((string)($_POST['specialization'] ?? '')),
        trim((string)($_POST['phone'] ?? '')),
        $id,
    ]);
    header('Location: index.php');
    exit;
}

$stmt = $pdo->prepare('SELECT * FROM masters WHERE id = ?');
$stmt->execute([$id]);
$item = $stmt->fetch();
if (!$item) {
    http_response_code(404);
    die('Мастер не найден');
}
?>
<!DOCTYPE html>
<html lang="ru">
<head><meta charset="UTF-8"><title>Редактировать мастера</title></head>
<body>
    <h1>Редактирование мастера</h1>
    <form method="post">
        <?= csrf_field() ?>
        Имя: <input type="text" name="full_name" value="<?= htmlspecialchars((string)$item['full_name'], ENT_QUOTES, 'UTF-8') ?>" required><br><br>
        Специализация: <input type="text" name="specialization" value="<?= htmlspecialchars((string)($item['specialization'] ?? ''), ENT_QUOTES, 'UTF-8') ?>"><br><br>
        Телефон: <input type="text" name="phone" value="<?= htmlspecialchars((string)($item['phone'] ?? ''), ENT_QUOTES, 'UTF-8') ?>"><br><br>
        <button type="submit">Обновить</button>
    </form>
    <a href="index.php">Назад</a>
</body>
</html>
