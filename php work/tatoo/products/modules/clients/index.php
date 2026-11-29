<?php
require_once '../../config.php';
require_once '../../auth.php';
require_once '../../csrf.php';

$clients = $pdo->query('SELECT * FROM clients ORDER BY id ASC')->fetchAll();
?>
<!DOCTYPE html>
<html lang="ru">
<head><meta charset="UTF-8"><title>Клиенты</title></head>
<body>
    <h1>Клиенты</h1>
    <a href="create.php">+ Добавить клиента</a> | <a href="../../index.php">На главную</a>
    <table border="1" cellpadding="8" style="margin-top: 15px;">
        <tr><th>ID</th><th>Имя</th><th>Телефон</th><th>Email</th><th>Действия</th></tr>
        <?php foreach ($clients as $c): ?>
        <tr>
            <td><?= (int)$c['id'] ?></td>
            <td><?= htmlspecialchars((string)$c['full_name'], ENT_QUOTES, 'UTF-8') ?></td>
            <td><?= htmlspecialchars((string)($c['phone'] ?? ''), ENT_QUOTES, 'UTF-8') ?></td>
            <td><?= htmlspecialchars((string)($c['email'] ?? ''), ENT_QUOTES, 'UTF-8') ?></td>
            <td>
                <a href="edit.php?id=<?= (int)$c['id'] ?>">Ред.</a> |
                <form action="delete.php" method="post" style="display:inline;">
                    <?= csrf_field() ?>
                    <input type="hidden" name="id" value="<?= (int)$c['id'] ?>">
                    <button type="submit" onclick="return confirm('Удалить клиента?')">Удалить</button>
                </form>
            </td>
        </tr>
        <?php endforeach; ?>
    </table>
</body>
</html>
