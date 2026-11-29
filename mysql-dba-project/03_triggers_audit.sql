-- =============================================================================
-- Проект: База данных проектной организации (MySQL 8.0+)
-- Файл:   03_triggers_audit.sql
-- Описание: Триггеры аудита (AFTER INSERT / UPDATE / DELETE) для таблиц
--           projects, contracts, tasks с записью JSON-снимков в audit_log,
--           а также триггеры бизнес-валидации бюджета и сроков.
-- =============================================================================

USE project_org_db;

DELIMITER $$

-- =============================================================================
-- БЛОК 1. Бизнес-валидация проектов и договоров (BEFORE INSERT / UPDATE)
-- =============================================================================

DROP TRIGGER IF EXISTS trg_projects_validate_bi $$
CREATE TRIGGER trg_projects_validate_bi
BEFORE INSERT ON projects
FOR EACH ROW
BEGIN
    -- Запрещаем создание проекта с неоправданно нулевым бюджетом в статусе in_progress
    IF NEW.status = 'in_progress' AND NEW.budget <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Ошибка валидации: активный проект должен иметь бюджет > 0';
    END IF;

    -- Проверка корректности дат (дублирует CHECK с понятным сообщением для приложения)
    IF NEW.end_date IS NOT NULL AND NEW.end_date < NEW.start_date THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Ошибка валидации: дата окончания проекта не может быть раньше даты начала';
    END IF;
END $$

DROP TRIGGER IF EXISTS trg_projects_validate_bu $$
CREATE TRIGGER trg_projects_validate_bu
BEFORE UPDATE ON projects
FOR EACH ROW
BEGIN
    IF NEW.status = 'in_progress' AND NEW.budget <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Ошибка валидации: нельзя перевести в работу проект с нулевым бюджетом';
    END IF;

    IF NEW.end_date IS NOT NULL AND NEW.end_date < NEW.start_date THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Ошибка валидации: дата окончания проекта не может быть раньше даты начала';
    END IF;

    -- Запрет на изменение бюджета уже завершённого проекта
    IF OLD.status = 'completed' AND NEW.budget <> OLD.budget THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Ошибка валидации: запрещено изменять бюджет завершённого проекта';
    END IF;
END $$

DROP TRIGGER IF EXISTS trg_tasks_completed_bu $$
CREATE TRIGGER trg_tasks_completed_bu
BEFORE UPDATE ON tasks
FOR EACH ROW
BEGIN
    -- Автоматически проставляем метку времени завершения задачи
    IF NEW.status = 'done' AND OLD.status <> 'done' AND NEW.completed_at IS NULL THEN
        SET NEW.completed_at = CURRENT_TIMESTAMP;
    ELSEIF NEW.status <> 'done' AND OLD.status = 'done' THEN
        SET NEW.completed_at = NULL;
    END IF;
END $$

-- =============================================================================
-- БЛОК 2. Триггеры аудита для таблицы PROJECTS
-- =============================================================================

DROP TRIGGER IF EXISTS trg_projects_audit_ai $$
CREATE TRIGGER trg_projects_audit_ai
AFTER INSERT ON projects
FOR EACH ROW
BEGIN
    INSERT INTO audit_log (table_name, record_id, action_type, changed_by, old_data, new_data)
    VALUES (
        'projects',
        NEW.project_id,
        'INSERT',
        CURRENT_USER(),
        NULL,
        JSON_OBJECT(
            'project_code',     NEW.project_code,
            'title',            NEW.title,
            'status',           NEW.status,
            'priority',         NEW.priority,
            'budget',           NEW.budget,
            'lead_engineer_id', NEW.lead_engineer_id,
            'start_date',       NEW.start_date,
            'end_date',         NEW.end_date
        )
    );
END $$

DROP TRIGGER IF EXISTS trg_projects_audit_au $$
CREATE TRIGGER trg_projects_audit_au
AFTER UPDATE ON projects
FOR EACH ROW
BEGIN
    INSERT INTO audit_log (table_name, record_id, action_type, changed_by, old_data, new_data)
    VALUES (
        'projects',
        NEW.project_id,
        'UPDATE',
        CURRENT_USER(),
        JSON_OBJECT(
            'project_code',     OLD.project_code,
            'title',            OLD.title,
            'status',           OLD.status,
            'priority',         OLD.priority,
            'budget',           OLD.budget,
            'lead_engineer_id', OLD.lead_engineer_id,
            'start_date',       OLD.start_date,
            'end_date',         OLD.end_date
        ),
        JSON_OBJECT(
            'project_code',     NEW.project_code,
            'title',            NEW.title,
            'status',           NEW.status,
            'priority',         NEW.priority,
            'budget',           NEW.budget,
            'lead_engineer_id', NEW.lead_engineer_id,
            'start_date',       NEW.start_date,
            'end_date',         NEW.end_date
        )
    );
END $$

DROP TRIGGER IF EXISTS trg_projects_audit_ad $$
CREATE TRIGGER trg_projects_audit_ad
AFTER DELETE ON projects
FOR EACH ROW
BEGIN
    INSERT INTO audit_log (table_name, record_id, action_type, changed_by, old_data, new_data)
    VALUES (
        'projects',
        OLD.project_id,
        'DELETE',
        CURRENT_USER(),
        JSON_OBJECT(
            'project_code',     OLD.project_code,
            'title',            OLD.title,
            'status',           OLD.status,
            'budget',           OLD.budget
        ),
        NULL
    );
END $$

-- =============================================================================
-- БЛОК 3. Триггеры аудита для таблицы CONTRACTS
-- =============================================================================

DROP TRIGGER IF EXISTS trg_contracts_audit_ai $$
CREATE TRIGGER trg_contracts_audit_ai
AFTER INSERT ON contracts
FOR EACH ROW
BEGIN
    INSERT INTO audit_log (table_name, record_id, action_type, changed_by, old_data, new_data)
    VALUES (
        'contracts',
        NEW.contract_id,
        'INSERT',
        CURRENT_USER(),
        NULL,
        JSON_OBJECT(
            'contract_number', NEW.contract_number,
            'project_id',      NEW.project_id,
            'customer_id',     NEW.customer_id,
            'signed_date',     NEW.signed_date,
            'amount',          NEW.amount,
            'payment_status',  NEW.payment_status
        )
    );
END $$

DROP TRIGGER IF EXISTS trg_contracts_audit_au $$
CREATE TRIGGER trg_contracts_audit_au
AFTER UPDATE ON contracts
FOR EACH ROW
BEGIN
    INSERT INTO audit_log (table_name, record_id, action_type, changed_by, old_data, new_data)
    VALUES (
        'contracts',
        NEW.contract_id,
        'UPDATE',
        CURRENT_USER(),
        JSON_OBJECT(
            'contract_number', OLD.contract_number,
            'amount',          OLD.amount,
            'payment_status',  OLD.payment_status
        ),
        JSON_OBJECT(
            'contract_number', NEW.contract_number,
            'amount',          NEW.amount,
            'payment_status',  NEW.payment_status
        )
    );
END $$

DROP TRIGGER IF EXISTS trg_contracts_audit_ad $$
CREATE TRIGGER trg_contracts_audit_ad
AFTER DELETE ON contracts
FOR EACH ROW
BEGIN
    INSERT INTO audit_log (table_name, record_id, action_type, changed_by, old_data, new_data)
    VALUES (
        'contracts',
        OLD.contract_id,
        'DELETE',
        CURRENT_USER(),
        JSON_OBJECT(
            'contract_number', OLD.contract_number,
            'project_id',      OLD.project_id,
            'amount',          OLD.amount,
            'payment_status',  OLD.payment_status
        ),
        NULL
    );
END $$

-- =============================================================================
-- БЛОК 4. Триггеры аудита для таблицы TASKS
-- =============================================================================

DROP TRIGGER IF EXISTS trg_tasks_audit_ai $$
CREATE TRIGGER trg_tasks_audit_ai
AFTER INSERT ON tasks
FOR EACH ROW
BEGIN
    INSERT INTO audit_log (table_name, record_id, action_type, changed_by, old_data, new_data)
    VALUES (
        'tasks',
        NEW.task_id,
        'INSERT',
        CURRENT_USER(),
        NULL,
        JSON_OBJECT(
            'project_id',  NEW.project_id,
            'assignee_id', NEW.assignee_id,
            'title',       NEW.title,
            'status',      NEW.status,
            'priority',    NEW.priority,
            'due_date',    NEW.due_date
        )
    );
END $$

DROP TRIGGER IF EXISTS trg_tasks_audit_au $$
CREATE TRIGGER trg_tasks_audit_au
AFTER UPDATE ON tasks
FOR EACH ROW
BEGIN
    INSERT INTO audit_log (table_name, record_id, action_type, changed_by, old_data, new_data)
    VALUES (
        'tasks',
        NEW.task_id,
        'UPDATE',
        CURRENT_USER(),
        JSON_OBJECT(
            'assignee_id',  OLD.assignee_id,
            'status',       OLD.status,
            'priority',     OLD.priority,
            'actual_hours', OLD.actual_hours,
            'due_date',     OLD.due_date
        ),
        JSON_OBJECT(
            'assignee_id',  NEW.assignee_id,
            'status',       NEW.status,
            'priority',     NEW.priority,
            'actual_hours', NEW.actual_hours,
            'due_date',     NEW.due_date
        )
    );
END $$

DROP TRIGGER IF EXISTS trg_tasks_audit_ad $$
CREATE TRIGGER trg_tasks_audit_ad
AFTER DELETE ON tasks
FOR EACH ROW
BEGIN
    INSERT INTO audit_log (table_name, record_id, action_type, changed_by, old_data, new_data)
    VALUES (
        'tasks',
        OLD.task_id,
        'DELETE',
        CURRENT_USER(),
        JSON_OBJECT(
            'project_id',  OLD.project_id,
            'assignee_id', OLD.assignee_id,
            'title',       OLD.title,
            'status',      OLD.status
        ),
        NULL
    );
END $$

DELIMITER ;
