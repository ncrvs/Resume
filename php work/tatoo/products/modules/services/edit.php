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

    $stmt = $pdo->prepare('UPDATE services SET name = ?, price = ?, duration_minutes = ? WHERE id = ?');
    $stmt->execute([
        trim((string)($_POST['name'] ?? '')),
        (float)($_POST['price'] ?? 0),
        (int)($_POST['duration_minutes'] ?? 0),
        $id,
    ]);
    header('Location: index.php');
    exit;
}

$stmt = $pdo->prepare('SELECT * FROM services WHERE id = ?');
$stmt->execute([$id]);
$item = $stmt->fetch();
if (!$item) {
    http_response_code(404);
    die('Услуга не найдена');
}
?>
<!DOCTYPE html>
<html lang="ru">
<head><meta charset="UTF-8"><title>Редактировать услугу</title></head>
<body>
    <h1>Редактирование услуги</h1>
    <form method="post">
        <?= csrf_field() ?>
        Название: <input type="text" name="name" value="<?= htmlspecialchars((string)$item['name'], ENT_QUOTES, 'UTF-8') ?>" required><br><br>
        Цена: <input type="number" step="0.01" min="0" name="price" value="<?= htmlspecialchars((string)$item['price'], ENT_QUOTES, 'UTF-8') ?>" required><br><br>
        Длительность (мин): <input type="number" min="1" name="duration_minutes" value="<?= (int)$item['duration_minutes'] ?>" required><br><br>
        <button type="submit">Обновить</button>
    </form>
    <a href="index.php">Назад</a>
</body>
</html>
