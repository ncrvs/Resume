# База данных проектной организации (`project_org_db`, MySQL 8)

Проект реляционной БД на **MySQL 8.0 (InnoDB)** для инженерно-проектной организации: схема в 3НФ, внешние ключи и ограничения, триггеры аудита изменений в JSON, хранимые процедуры с транзакциями, аналитические SQL-запросы, проверка планов выполнения (`EXPLAIN`), роли доступа и скрипты резервного копирования.

## Структура проекта

| Файл | Назначение |
|---|---|
| `01_schema.sql` | Схема из 12 таблиц (3НФ), `FOREIGN KEY` (`RESTRICT`/`CASCADE`/`SET NULL`), `CHECK`, `ENUM`, `DECIMAL(12,2)`, составные индексы |
| `02_seed_data.sql` | Реалистичный набор тестовых данных (отделы, инженеры, заказчики, объекты, проекты, договоры, задачи, оборудование, субподряды) |
| `03_triggers_audit.sql` | Триггеры аудита (`AFTER INSERT/UPDATE/DELETE`) с записью `old_data`/`new_data` в формате JSON + триггеры бизнес-валидации |
| `04_views_and_procedures.sql` | 3 аналитических `VIEW` (`v_project_summary`, `v_employee_workload`, `v_overdue_tasks`) и 2 транзакционные процедуры (`sp_create_project_with_contract`, `sp_reassign_employee_tasks`) |
| `05_analytics_queries.sql` | 12 аналитических запросов (`JOIN`, `GROUP BY + HAVING`, `COALESCE`, коррелированные подзапросы, рекурсивный `CTE`, `RANK()`, `ROW_NUMBER()`, `SUM() OVER`) и разбор оптимизации `EXPLAIN` |
| `06_users_roles_and_backup.sql` | Ролевая модель доступа (`role_app_rw`, `role_analyst_ro`, `role_backup`), `GRANT`/`REVOKE`, политика паролей |
| `scripts/backup_mysql.sh` | Bash-скрипт консистентного бэкапа (`mysqldump --single-transaction --routines --triggers`), SHA-256, ротации (7 дней) и DR-проверки восстановления |
| `scripts/backup_mysql.ps1` | Аналогичный PowerShell-скрипт для Windows-серверов |
| `er_diagram.md` | Mermaid ER-диаграмма всех 12 таблиц, политика связей и обоснование нормализации (1НФ/2НФ/3НФ) |

## Быстрый старт (развёртывание)

```bash
# Последовательное развёртывание БД в MySQL 8.0+
mysql -u root -p < 01_schema.sql
mysql -u root -p < 02_seed_data.sql
mysql -u root -p < 03_triggers_audit.sql
mysql -u root -p < 04_views_and_procedures.sql
mysql -u root -p < 06_users_roles_and_backup.sql

# Запуск аналитических запросов и проверка EXPLAIN
mysql -u root -p < 05_analytics_queries.sql
```

### Запуск резервного копирования

```bash
# Linux (с проверкой восстановления во временную БД)
chmod +x scripts/backup_mysql.sh
DB_USER=mysql_backup BACKUP_DIR=/var/backups/mysql ./scripts/backup_mysql.sh --verify-restore
```

```powershell
# Windows PowerShell
.\scripts\backup_mysql.ps1 -Database "project_org_db" -User "mysql_backup" -BackupDir "C:\Backups\MySQL" -RetentionDays 7 -VerifyRestore
```

## Особенности реализации

1. **Консистентные онлайн-бэкапы без простоя:** используется `--single-transaction --quick` (MVCC-снимок InnoDB не блокирует `INSERT`/`UPDATE` от пользователей).
2. **Атомарность в хранимых процедурах:** `DECLARE EXIT HANDLER FOR SQLEXCEPTION` гарантирует `ROLLBACK` при любой ошибке (например, конфликт уникального номера договора откатывает и только что созданный проект). В `sp_reassign_employee_tasks` используется `SELECT ... FOR UPDATE` для защиты от гонки обновлений.
3. **Аудит без возможности подделки со стороны приложения:** роль `role_app_rw` имеет права `SELECT/INSERT/UPDATE/DELETE` на рабочие таблицы, но через `REVOKE` лишена прав на прямую запись в `audit_log` — журнал заполняется исключительно триггерами.
4. **Оптимизация по правилу ESR (Equality → Sort/Range):** в `05_analytics_queries.sql` показано, как добавление составного индекса `(status, priority, due_date)` переводит запрос поиска просроченных задач из `type=ALL` (Full Table Scan) в `type=range`.
