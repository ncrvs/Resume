<?php
require_once '../../config.php';
require_once '../../auth.php';
require_once '../../csrf.php';

$items = $pdo->query('SELECT * FROM masters ORDER BY id ASC')->fetchAll();
?>
<!DOCTYPE html>
<html lang="ru">
<head><meta charset="UTF-8"><title>Мастера</title></head>
<body>
    <h1>Мастера</h1>
    <a href="create.php">+ Добавить мастера</a> | <a href="../../index.php">На главную</a>
    <table border="1" cellpadding="8" style="margin-top: 15px;">
        <tr><th>ID</th><th>Имя</th><th>Специализация</th><th>Телефон</th><th>Действия</th></tr>
        <?php foreach ($items as $item): ?>
        <tr>
            <td><?= (int)$item['id'] ?></td>
            <td><?= htmlspecialchars((string)$item['full_name'], ENT_QUOTES, 'UTF-8') ?></td>
            <td><?= htmlspecialchars((string)($item['specialization'] ?? ''), ENT_QUOTES, 'UTF-8') ?></td>
            <td><?= htmlspecialchars((string)($item['phone'] ?? ''), ENT_QUOTES, 'UTF-8') ?></td>
            <td>
                <a href="edit.php?id=<?= (int)$item['id'] ?>">Ред.</a> |
                <form action="delete.php" method="post" style="display:inline;">
                    <?= csrf_field() ?>
                    <input type="hidden" name="id" value="<?= (int)$item['id'] ?>">
                    <button type="submit" onclick="return confirm('Удалить мастера?')">Удалить</button>
                </form>
            </td>
        </tr>
        <?php endforeach; ?>
    </table>
</body>
</html>
