<?php
require_once '../../config.php';
require_once '../../auth.php';
require_once '../../csrf.php';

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
        'INSERT INTO appointments (client_id, master_id, service_id, appointment_date, appointment_time, status)
         VALUES (?, ?, ?, ?, ?, ?)'
    );
    $stmt->execute([
        (int)($_POST['client_id'] ?? 0),
        (int)($_POST['master_id'] ?? 0),
        (int)($_POST['service_id'] ?? 0),
        (string)($_POST['appointment_date'] ?? ''),
        (string)($_POST['appointment_time'] ?? ''),
        $status,
    ]);
    header('Location: index.php');
    exit;
}
?>
<!DOCTYPE html>
<html lang="ru">
<head><meta charset="UTF-8"><title>Новая запись</title></head>
<body>
    <h1>Новая запись</h1>
    <form method="post">
        <?= csrf_field() ?>
        Клиент:
        <select name="client_id" required>
            <?php foreach ($clients as $c): ?>
                <option value="<?= (int)$c['id'] ?>"><?= htmlspecialchars((string)$c['full_name'], ENT_QUOTES, 'UTF-8') ?></option>
            <?php endforeach; ?>
        </select><br><br>

        Мастер:
        <select name="master_id" required>
            <?php foreach ($masters as $m): ?>
                <option value="<?= (int)$m['id'] ?>"><?= htmlspecialchars((string)$m['full_name'], ENT_QUOTES, 'UTF-8') ?></option>
            <?php endforeach; ?>
        </select><br><br>

        Услуга:
        <select name="service_id" required>
            <?php foreach ($services as $s): ?>
                <option value="<?= (int)$s['id'] ?>"><?= htmlspecialchars((string)$s['name'], ENT_QUOTES, 'UTF-8') ?></option>
            <?php endforeach; ?>
        </select><br><br>

        Дата: <input type="date" name="appointment_date" required><br><br>
        Время: <input type="time" name="appointment_time" required><br><br>
        Статус:
        <select name="status">
            <option value="запланировано">Запланировано</option>
            <option value="выполнено">Выполнено</option>
            <option value="отменено">Отменено</option>
        </select><br><br>

        <button type="submit">Сохранить</button>
    </form>
    <a href="index.php">Назад</a>
</body>
</html>
