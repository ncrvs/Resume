<?php
require_once '../../config.php';
require_once '../../auth.php';
require_once '../../csrf.php';

$sql = "SELECT a.*, c.full_name AS client_name, m.full_name AS master_name, s.name AS service_name
        FROM appointments a
        JOIN clients c ON a.client_id = c.id
        JOIN masters m ON a.master_id = m.id
        JOIN services s ON a.service_id = s.id
        ORDER BY a.appointment_date DESC, a.appointment_time DESC";
$items = $pdo->query($sql)->fetchAll();
?>
<!DOCTYPE html>
<html lang="ru">
<head><meta charset="UTF-8"><title>Записи</title></head>
<body>
    <h1>Журнал записей</h1>
    <a href="create.php">+ Создать запись</a> | <a href="../../index.php">На главную</a>
    <table border="1" cellpadding="8" style="margin-top: 15px;">
        <tr><th>ID</th><th>Клиент</th><th>Мастер</th><th>Услуга</th><th>Дата</th><th>Время</th><th>Статус</th><th>Действия</th></tr>
        <?php foreach ($items as $item): ?>
        <tr>
            <td><?= (int)$item['id'] ?></td>
            <td><?= htmlspecialchars((string)$item['client_name'], ENT_QUOTES, 'UTF-8') ?></td>
            <td><?= htmlspecialchars((string)$item['master_name'], ENT_QUOTES, 'UTF-8') ?></td>
            <td><?= htmlspecialchars((string)$item['service_name'], ENT_QUOTES, 'UTF-8') ?></td>
            <td><?= htmlspecialchars((string)$item['appointment_date'], ENT_QUOTES, 'UTF-8') ?></td>
            <td><?= htmlspecialchars((string)$item['appointment_time'], ENT_QUOTES, 'UTF-8') ?></td>
            <td><?= htmlspecialchars((string)$item['status'], ENT_QUOTES, 'UTF-8') ?></td>
            <td>
                <a href="edit.php?id=<?= (int)$item['id'] ?>">Ред.</a> |
                <form action="delete.php" method="post" style="display:inline;">
                    <?= csrf_field() ?>
                    <input type="hidden" name="id" value="<?= (int)$item['id'] ?>">
                    <button type="submit" onclick="return confirm('Удалить запись?')">Удалить</button>
                </form>
            </td>
        </tr>
        <?php endforeach; ?>
    </table>
</body>
</html>
