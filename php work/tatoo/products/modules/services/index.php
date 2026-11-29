<?php
require_once '../../config.php';
require_once '../../auth.php';
require_once '../../csrf.php';

$items = $pdo->query('SELECT * FROM services ORDER BY id ASC')->fetchAll();
?>
<!DOCTYPE html>
<html lang="ru">
<head><meta charset="UTF-8"><title>Услуги</title></head>
<body>
    <h1>Услуги</h1>
    <a href="create.php">+ Добавить услугу</a> | <a href="../../index.php">На главную</a>
    <table border="1" cellpadding="8" style="margin-top: 15px;">
        <tr><th>ID</th><th>Название</th><th>Цена</th><th>Длительность (мин)</th><th>Действия</th></tr>
        <?php foreach ($items as $item): ?>
        <tr>
            <td><?= (int)$item['id'] ?></td>
            <td><?= htmlspecialchars((string)$item['name'], ENT_QUOTES, 'UTF-8') ?></td>
            <td><?= htmlspecialchars((string)$item['price'], ENT_QUOTES, 'UTF-8') ?> руб.</td>
            <td><?= (int)$item['duration_minutes'] ?></td>
            <td>
                <a href="edit.php?id=<?= (int)$item['id'] ?>">Ред.</a> |
                <form action="delete.php" method="post" style="display:inline;">
                    <?= csrf_field() ?>
                    <input type="hidden" name="id" value="<?= (int)$item['id'] ?>">
                    <button type="submit" onclick="return confirm('Удалить услугу?')">Удалить</button>
                </form>
            </td>
        </tr>
        <?php endforeach; ?>
    </table>
</body>
</html>
