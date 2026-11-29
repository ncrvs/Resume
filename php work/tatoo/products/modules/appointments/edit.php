<?php
require_once '../../config.php';
require_once '../../auth.php';
require_once '../../csrf.php';

$id = filter_input(INPUT_GET, 'id', FILTER_VALIDATE_INT);
if (!$id) {
    http_response_code(400);
    die('Некорректный ID');
}

$clients = $pdo->query('SELECT id, full_name FROM clients ORDER BY full_name ASC')->fetchAll();
$masters = $pdo->query('SELECT id, full_name FROM masters ORDER BY full_name ASC')->fetchAll();
$services = $pdo->query('SELECT id, name FROM services ORDER BY name ASC')->fetchAll();

$allowedStatuses = ['запланировано', 'выполнено', 'отменено'];

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    require_csrf_token();

    $status = (string)($_POST['status'] ?? 'запланировано');
    if (!in_array($status, $allowedStatuses, true)) {
        $status = 'запланировано';
    }

    $stmt = $pdo->prepare(
        'UPDATE appointments
         SET client_id = ?, master_id = ?, service_id = ?, appointment_date = ?, appointment_time = ?, status = ?
         WHERE id = ?'
    );
    $stmt->execute([
        (int)($_POST['client_id'] ?? 0),
        (int)($_POST['master_id'] ?? 0),
        (int)($_POST['service_id'] ?? 0),
        (string)($_POST['appointment_date'] ?? ''),
        (string)($_POST['appointment_time'] ?? ''),
        $status,
        $id,
    ]);
    header('Location: index.php');
    exit;
}

$stmt = $pdo->prepare('SELECT * FROM appointments WHERE id = ?');
$stmt->execute([$id]);
$item = $stmt->fetch();
if (!$item) {
    http_response_code(404);
    die('Запись не найдена');
}
?>
<!DOCTYPE html>
<html lang="ru">
<head><meta charset="UTF-8"><title>Редактировать запись</title></head>
<body>
    <h1>Редактирование записи</h1>
    <form method="post">
        <?= csrf_field() ?>
        Клиент:
        <select name="client_id" required>
            <?php foreach ($clients as $c): ?>
                <option value="<?= (int)$c['id'] ?>" <?= (int)$c['id'] === (int)$item['client_id'] ? 'selected' : '' ?>>
                    <?= htmlspecialchars((string)$c['full_name'], ENT_QUOTES, 'UTF-8') ?>
                </option>
            <?php endforeach; ?>
        </select><br><br>

        Мастер:
        <select name="master_id" required>
            <?php foreach ($masters as $m): ?>
                <option value="<?= (int)$m['id'] ?>" <?= (int)$m['id'] === (int)$item['master_id'] ? 'selected' : '' ?>>
                    <?= htmlspecialchars((string)$m['full_name'], ENT_QUOTES, 'UTF-8') ?>
                </option>
            <?php endforeach; ?>
        </select><br><br>

        Услуга:
        <select name="service_id" required>
            <?php foreach ($services as $s): ?>
                <option value="<?= (int)$s['id'] ?>" <?= (int)$s['id'] === (int)$item['service_id'] ? 'selected' : '' ?>>
                    <?= htmlspecialchars((string)$s['name'], ENT_QUOTES, 'UTF-8') ?>
                </option>
            <?php endforeach; ?>
        </select><br><br>

        Дата: <input type="date" name="appointment_date" value="<?= htmlspecialchars((string)$item['appointment_date'], ENT_QUOTES, 'UTF-8') ?>" required><br><br>
        Время: <input type="time" name="appointment_time" value="<?= htmlspecialchars((string)$item['appointment_time'], ENT_QUOTES, 'UTF-8') ?>" required><br><br>
        Статус:
        <select name="status">
            <option value="запланировано" <?= $item['status'] === 'запланировано' ? 'selected' : '' ?>>Запланировано</option>
            <option value="выполнено" <?= $item['status'] === 'выполнено' ? 'selected' : '' ?>>Выполнено</option>
            <option value="отменено" <?= $item['status'] === 'отменено' ? 'selected' : '' ?>>Отменено</option>
        </select><br><br>

        <button type="submit">Обновить</button>
    </form>
    <a href="index.php">Назад</a>
</body>
</html>
