# Tattoo Salon CRM (PHP + MySQL)

Веб-приложение (CRM) для управления тату-салоном на **PHP (PDO)** и **MySQL**.

## Функционал

- Авторизация администратора на базе PHP-сессий (`login.php`, `auth.php`, `logout.php`).
- Полный CRUD по четырём сущностям:
  - **Клиенты** (`modules/clients/`) — ФИО, телефон, email.
  - **Мастера** (`modules/masters/`) — ФИО, специализация, телефон.
  - **Услуги** (`modules/services/`) — название, стоимость, длительность (мин).
  - **Записи на сеанс** (`modules/appointments/`) — связывание клиента, мастера и услуги через `JOIN`, дата, время, статус (`запланировано` / `выполнено` / `отменено`).

## Схема базы данных (`tattoo_salon.sql`)

- `users` (`id`, `username` UNIQUE, `password` — bcrypt-хэш)
- `clients` (`id`, `full_name`, `phone`, `email`)
- `masters` (`id`, `full_name`, `specialization`, `phone`)
- `services` (`id`, `name`, `price`, `duration_minutes`)
- `appointments` (`id`, `client_id` FK, `master_id` FK, `service_id` FK, `appointment_date`, `appointment_time`, `status`) — настроены внешние ключи `ON DELETE CASCADE`.

## Реализованные меры безопасности

1. **Защита от SQL-инъекций**: все запросы с пользовательскими данными выполняются через **PDO Prepared Statements** с отключённой эмуляцией (`PDO::ATTR_EMULATE_PREPARES => false`).
2. **Безопасное хранение паролей**: пароли хранятся в виде bcrypt-хэшей (`password_hash`), проверка при входе выполняется через `password_verify`.
3. **Защита от CSRF**: модуль `csrf.php` генерирует криптостойкий токен (`random_bytes(32)`), проверяемый через `hash_equals` во всех POST-формах (`login.php`, `create.php`, `edit.php`, `delete.php`).
4. **Защита от XSS**: весь пользовательский вывод экранируется с помощью `htmlspecialchars(..., ENT_QUOTES, 'UTF-8')`.
5. **Защита сессий и cookie**:
   - `session_regenerate_id(true)` после успешного входа (защита от Session Fixation).
   - Флаг `httponly` для cookie сессии и `last_user`.
   - Полная очистка `$_SESSION` и удаление cookie сессии в `logout.php`.
6. **Безопасная конфигурация**: учётные данные БД читаются из переменных окружения (`DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, `DB_PASS`), а детали ошибок БД пишутся в `error_log` без раскрытия пользователю.

## Инструкция по запуску

1. Создайте базу данных `tattoo_salon` в MySQL / phpMyAdmin и импортируйте файл `tattoo_salon.sql`.
2. При необходимости задайте переменные окружения (по умолчанию используются `localhost`, `3306`, `tattoo_salon`, `root`, пустой пароль):
   ```bash
   export DB_HOST=localhost
   export DB_PORT=3306
   export DB_NAME=tattoo_salon
   export DB_USER=root
   export DB_PASS=""
   ```
3. Запустите встроенный PHP-сервер из папки `tatoo/products` (либо настройте домен в OpenServer / XAMPP / Apache):
   ```bash
   cd tatoo/products
   php -S 127.0.0.1:8080
   ```
4. Откройте в браузере `http://127.0.0.1:8080/login.php`.

### Учётные данные по умолчанию

- **Логин**: `admin`
- **Пароль**: `admin123`

Чтобы сгенерировать новый bcrypt-хэш пароля:
```bash
php -r "echo password_hash('новый_пароль', PASSWORD_BCRYPT) . PHP_EOL;"
```
