-- =============================================================================
-- Проект: База данных проектной организации (MySQL 8.0+)
-- Файл:   06_users_roles_and_backup.sql
-- Описание: Ролевая модель доступа (RBAC) по принципу наименьших привилегий:
--           role_app_rw (приложение), role_analyst_ro (аналитика), role_backup (бэкапы).
--           Внимание: заменяйте пароли в production и используйте TLS (REQUIRE SSL).
-- =============================================================================

USE project_org_db;

-- -----------------------------------------------------------------------------
-- 1. Создание ролей
-- -----------------------------------------------------------------------------
CREATE ROLE IF NOT EXISTS
    'role_app_rw',
    'role_analyst_ro',
    'role_backup';

-- -----------------------------------------------------------------------------
-- 2. Назначение привилегий ролям (Principle of Least Privilege)
-- -----------------------------------------------------------------------------

-- 2.1 Приложение: чтение и запись данных + выполнение хранимых процедур,
--     но БЕЗ DDL (DROP/ALTER/CREATE) и БЕЗ прямого изменения audit_log.
GRANT SELECT, INSERT, UPDATE, DELETE ON project_org_db.* TO 'role_app_rw';
GRANT EXECUTE ON project_org_db.* TO 'role_app_rw';
-- Отзываем право модификации журнала аудита напрямую (его пишут только триггеры)
REVOKE INSERT, UPDATE, DELETE ON project_org_db.audit_log FROM 'role_app_rw';

-- 2.2 Аналитик / BI-система: только чтение представлений и основных таблиц
GRANT SELECT ON project_org_db.v_project_summary   TO 'role_analyst_ro';
GRANT SELECT ON project_org_db.v_employee_workload TO 'role_analyst_ro';
GRANT SELECT ON project_org_db.v_overdue_tasks     TO 'role_analyst_ro';
GRANT SELECT ON project_org_db.departments         TO 'role_analyst_ro';
GRANT SELECT ON project_org_db.projects            TO 'role_analyst_ro';
GRANT SELECT ON project_org_db.contracts           TO 'role_analyst_ro';
GRANT SELECT ON project_org_db.tasks               TO 'role_analyst_ro';
GRANT SELECT ON project_org_db.customers           TO 'role_analyst_ro';
GRANT SELECT ON project_org_db.objects             TO 'role_analyst_ro';

-- 2.3 Сервисная роль резервного копирования (для mysqldump --single-transaction)
--     PROCESS нужен для чтения таблиц InnoDB tablespaces, SHOW VIEW/TRIGGER/EVENT — для полного дампа.
GRANT SELECT, LOCK TABLES, SHOW VIEW, TRIGGER, EVENT ON project_org_db.* TO 'role_backup';
GRANT PROCESS ON *.* TO 'role_backup';

-- -----------------------------------------------------------------------------
-- 3. Создание учётных записей и привязка ролей
-- -----------------------------------------------------------------------------
CREATE USER IF NOT EXISTS 'app_backend'@'10.10.40.%'
    IDENTIFIED BY 'AppStrong#Pass2026!'
    PASSWORD EXPIRE INTERVAL 90 DAY;

CREATE USER IF NOT EXISTS 'bi_analyst'@'10.10.20.%'
    IDENTIFIED BY 'AnalystRead#2026!'
    FAILED_LOGIN_ATTEMPTS 5
    PASSWORD_LOCK_TIME 1;

CREATE USER IF NOT EXISTS 'mysql_backup'@'localhost'
    IDENTIFIED BY 'BackupVault#2026!';

-- Привязка ролей
GRANT 'role_app_rw'     TO 'app_backend'@'10.10.40.%';
GRANT 'role_analyst_ro' TO 'bi_analyst'@'10.10.20.%';
GRANT 'role_backup'     TO 'mysql_backup'@'localhost';

-- Активация ролей по умолчанию при входе пользователя
SET DEFAULT ROLE 'role_app_rw'     TO 'app_backend'@'10.10.40.%';
SET DEFAULT ROLE 'role_analyst_ro' TO 'bi_analyst'@'10.10.20.%';
SET DEFAULT ROLE 'role_backup'     TO 'mysql_backup'@'localhost';

FLUSH PRIVILEGES;

-- -----------------------------------------------------------------------------
-- 4. Проверка выданных прав (диагностические команды для DBA)
-- -----------------------------------------------------------------------------
SHOW GRANTS FOR 'app_backend'@'10.10.40.%' USING 'role_app_rw';
SHOW GRANTS FOR 'bi_analyst'@'10.10.20.%'  USING 'role_analyst_ro';
SHOW GRANTS FOR 'mysql_backup'@'localhost' USING 'role_backup';
