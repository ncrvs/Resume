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

    $stmt = $pdo->prepare('UPDATE clients SET full_name = ?, phone = ?, email = ? WHERE id = ?');
    $stmt->execute([
        trim((string)($_POST['full_name'] ?? '')),
        trim((string)($_POST['phone'] ?? '')),
        trim((string)($_POST['email'] ?? '')),
        $id,
    ]);
    header('Location: index.php');
    exit;
}

$stmt = $pdo->prepare('SELECT * FROM clients WHERE id = ?');
$stmt->execute([$id]);
$client = $stmt->fetch();
if (!$client) {
    http_response_code(404);
    die('Клиент не найден');
}
?>
<!DOCTYPE html>
<html lang="ru">
<head><meta charset="UTF-8"><title>Редактировать клиента</title></head>
<body>
    <h1>Редактирование клиента</h1>
    <form method="post">
        <?= csrf_field() ?>
        <input type="hidden" name="id" value="<?= (int)$client['id'] ?>">
        Имя: <input type="text" name="full_name" value="<?= htmlspecialchars((string)$client['full_name'], ENT_QUOTES, 'UTF-8') ?>" required><br><br>
        Телефон: <input type="text" name="phone" value="<?= htmlspecialchars((string)($client['phone'] ?? ''), ENT_QUOTES, 'UTF-8') ?>"><br><br>
        Email: <input type="email" name="email" value="<?= htmlspecialchars((string)($client['email'] ?? ''), ENT_QUOTES, 'UTF-8') ?>"><br><br>
        <button type="submit">Обновить</button>
    </form>
    <a href="index.php">Назад</a>
</body>
</html>
