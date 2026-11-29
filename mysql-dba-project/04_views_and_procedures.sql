-- =============================================================================
-- Проект: База данных проектной организации (MySQL 8.0+)
-- Файл:   04_views_and_procedures.sql
-- Описание: 3 аналитических представления (VIEW) и 2 транзакционные хранимые
--           процедуры с обработкой ошибок (DECLARE EXIT HANDLER FOR SQLEXCEPTION).
-- =============================================================================

USE project_org_db;

-- =============================================================================
-- 1. ПРЕДСТАВЛЕНИЯ (VIEWS)
-- =============================================================================

-- 1.1 Сводка по проектам: заказчик, объект, ГИП, суммы контрактов, субподрядов и задач
CREATE OR REPLACE VIEW v_project_summary AS
SELECT
    p.project_id,
    p.project_code,
    p.title                                      AS project_title,
    p.status                                     AS project_status,
    p.priority,
    c.company_name                               AS customer_name,
    o.name                                       AS object_name,
    o.object_type,
    COALESCE(e.full_name, 'Не назначен')         AS lead_engineer,
    p.budget,
    COALESCE(ct.total_contract_amount, 0.00)     AS total_contract_amount,
    COALESCE(sw.total_subcontract_cost, 0.00)    AS total_subcontract_cost,
    (p.budget - COALESCE(sw.total_subcontract_cost, 0.00)) AS remaining_internal_budget,
    COALESCE(tk.total_tasks, 0)                  AS total_tasks,
    COALESCE(tk.done_tasks, 0)                   AS done_tasks,
    CASE
        WHEN COALESCE(tk.total_tasks, 0) = 0 THEN 0.0
        ELSE ROUND(tk.done_tasks * 100.0 / tk.total_tasks, 1)
    END                                          AS completion_pct,
    p.start_date,
    p.end_date
FROM projects p
INNER JOIN objects o     ON o.object_id   = p.object_id
INNER JOIN customers c   ON c.customer_id = o.customer_id
LEFT  JOIN employees e   ON e.employee_id = p.lead_engineer_id
LEFT  JOIN (
    SELECT project_id, SUM(amount) AS total_contract_amount
    FROM contracts
    WHERE payment_status <> 'terminated'
    GROUP BY project_id
) ct ON ct.project_id = p.project_id
LEFT  JOIN (
    SELECT project_id, SUM(cost) AS total_subcontract_cost
    FROM subcontractor_works
    GROUP BY project_id
) sw ON sw.project_id = p.project_id
LEFT  JOIN (
    SELECT
        project_id,
        COUNT(*) AS total_tasks,
        SUM(CASE WHEN status = 'done' THEN 1 ELSE 0 END) AS done_tasks
    FROM tasks
    WHERE status <> 'cancelled'
    GROUP BY project_id
) tk ON tk.project_id = p.project_id;

-- 1.2 Загрузка сотрудников: количество активных/завершённых задач и часов
CREATE OR REPLACE VIEW v_employee_workload AS
SELECT
    e.employee_id,
    e.full_name,
    e.position,
    e.status                                     AS employee_status,
    d.code                                       AS dept_code,
    d.name                                       AS department_name,
    COUNT(t.task_id)                             AS total_assigned_tasks,
    SUM(CASE WHEN t.status IN ('todo', 'in_progress', 'review') THEN 1 ELSE 0 END) AS active_tasks,
    SUM(CASE WHEN t.status = 'done' THEN 1 ELSE 0 END)                             AS completed_tasks,
    COALESCE(SUM(CASE WHEN t.status IN ('todo', 'in_progress', 'review')
                      THEN t.estimated_hours ELSE 0 END), 0.00)                    AS active_est_hours,
    COALESCE(SUM(t.actual_hours), 0.00)                                            AS total_logged_hours
FROM employees e
INNER JOIN departments d ON d.department_id = e.department_id
LEFT  JOIN tasks t       ON t.assignee_id   = e.employee_id AND t.status <> 'cancelled'
GROUP BY
    e.employee_id, e.full_name, e.position, e.status, d.code, d.name;

-- 1.3 Просроченные задачи (не закрыты и срок due_date уже прошёл)
CREATE OR REPLACE VIEW v_overdue_tasks AS
SELECT
    t.task_id,
    p.project_code,
    p.title                                      AS project_title,
    t.title                                      AS task_title,
    t.status,
    t.priority,
    COALESCE(e.full_name, 'Не назначен')         AS assignee_name,
    d.name                                       AS department_name,
    t.due_date,
    DATEDIFF(CURDATE(), t.due_date)              AS days_overdue,
    t.estimated_hours,
    t.actual_hours
FROM tasks t
INNER JOIN projects p    ON p.project_id    = t.project_id
LEFT  JOIN employees e   ON e.employee_id   = t.assignee_id
LEFT  JOIN departments d ON d.department_id = e.department_id
WHERE t.status IN ('todo', 'in_progress', 'review')
  AND t.due_date < CURDATE()
ORDER BY days_overdue DESC, t.priority DESC;

-- =============================================================================
-- 2. ХРАНИМЫЕ ПРОЦЕДУРЫ С ТРАНЗАКЦИЯМИ
-- =============================================================================

DELIMITER $$

-- -----------------------------------------------------------------------------
-- 2.1 sp_create_project_with_contract
-- Атомарно создаёт проект и сразу привязанный к нему договор.
-- При любой SQL-ошибке (например, дубликат номера договора или неверный FK)
-- выполняется полный ROLLBACK, чтобы не осталось «осиротевшего» проекта.
-- -----------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_create_project_with_contract $$
CREATE PROCEDURE sp_create_project_with_contract(
    IN  p_project_code    VARCHAR(24),
    IN  p_object_id       INT UNSIGNED,
    IN  p_lead_engineer   INT UNSIGNED,
    IN  p_title           VARCHAR(200),
    IN  p_priority        VARCHAR(16),
    IN  p_budget          DECIMAL(12, 2),
    IN  p_start_date      DATE,
    IN  p_end_date        DATE,
    IN  p_contract_number VARCHAR(40),
    IN  p_signed_date     DATE,
    OUT out_project_id    INT UNSIGNED,
    OUT out_contract_id   INT UNSIGNED
)
BEGIN
    DECLARE v_customer_id INT UNSIGNED;

    -- Любая ошибка внутри транзакции приводит к откату и пробросу исключения наружу
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET out_project_id  = NULL;
        SET out_contract_id = NULL;
        RESIGNAL;
    END;

    -- Проверяем существование объекта и получаем его заказчика
    SELECT customer_id
      INTO v_customer_id
      FROM objects
     WHERE object_id = p_object_id;

    IF v_customer_id IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Объект с указанным object_id не найден';
    END IF;

    START TRANSACTION;

    INSERT INTO projects (
        project_code, object_id, lead_engineer_id, title,
        status, priority, budget, start_date, end_date
    ) VALUES (
        p_project_code, p_object_id, p_lead_engineer, p_title,
        'planned', p_priority, p_budget, p_start_date, p_end_date
    );

    SET out_project_id = LAST_INSERT_ID();

    INSERT INTO contracts (
        contract_number, project_id, customer_id,
        signed_date, amount, payment_status
    ) VALUES (
        p_contract_number, out_project_id, v_customer_id,
        p_signed_date, p_budget, 'signed'
    );

    SET out_contract_id = LAST_INSERT_ID();

    COMMIT;
END $$

-- -----------------------------------------------------------------------------
-- 2.2 sp_reassign_employee_tasks
-- Безопасно переносит все незавершённые задачи сотрудника (например, ушедшего
-- в отпуск или уволенного) на другого активного сотрудника в рамках транзакции.
-- -----------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_reassign_employee_tasks $$
CREATE PROCEDURE sp_reassign_employee_tasks(
    IN  p_from_employee_id INT UNSIGNED,
    IN  p_to_employee_id   INT UNSIGNED,
    OUT out_reassigned_cnt INT
)
BEGIN
    DECLARE v_target_status VARCHAR(20);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET out_reassigned_cnt = 0;
        RESIGNAL;
    END;

    IF p_from_employee_id = p_to_employee_id THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Нельзя переназначить задачи самому себе';
    END IF;

    SELECT status
      INTO v_target_status
      FROM employees
     WHERE employee_id = p_to_employee_id;

    IF v_target_status IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Целевой сотрудник не найден';
    END IF;

    IF v_target_status <> 'active' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Целевой сотрудник должен иметь статус active';
    END IF;

    START TRANSACTION;

    -- Блокируем переносимые строки до конца транзакции (FOR UPDATE)
    SELECT task_id
      FROM tasks
     WHERE assignee_id = p_from_employee_id
       AND status IN ('todo', 'in_progress', 'review')
       FOR UPDATE;

    UPDATE tasks
       SET assignee_id = p_to_employee_id
     WHERE assignee_id = p_from_employee_id
       AND status IN ('todo', 'in_progress', 'review');

    SET out_reassigned_cnt = ROW_COUNT();

    COMMIT;
END $$

DELIMITER ;

-- Пример вызова процедур (закомментировано, чтобы не менять сид-данные при развёртывании):
-- CALL sp_create_project_with_contract(
--     'PRJ-2026-099', 1, 1, 'Тестовый проект паркинга', 'medium',
--     3500000.00, '2026-05-01', '2026-11-01', 'DOG-2026/99-T', '2026-04-28',
--     @new_prj_id, @new_ctr_id
-- );
-- SELECT @new_prj_id AS project_id, @new_ctr_id AS contract_id;
--
-- CALL sp_reassign_employee_tasks(9, 8, @moved_tasks);
-- SELECT @moved_tasks AS reassigned_tasks;
