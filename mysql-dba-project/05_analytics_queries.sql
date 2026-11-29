-- =============================================================================
-- Проект: База данных проектной организации (MySQL 8.0+)
-- Файл:   05_analytics_queries.sql
-- Описание: Аналитические SQL-запросы (JOIN, GROUP BY,
--           HAVING, COALESCE, коррелированные подзапросы, CTE, оконные функции)
--           + демонстрация оптимизации плана выполнения через EXPLAIN ANALYZE.
-- =============================================================================

USE project_org_db;

-- -----------------------------------------------------------------------------
-- Запрос 1. INNER JOIN + агрегация: сумма договоров по каждому заказчику
-- -----------------------------------------------------------------------------
SELECT
    c.company_name,
    c.city,
    COUNT(ct.contract_id)      AS contracts_count,
    SUM(ct.amount)             AS total_contract_sum,
    AVG(ct.amount)             AS avg_contract_amount
FROM customers c
INNER JOIN contracts ct ON ct.customer_id = c.customer_id
WHERE ct.payment_status <> 'terminated'
GROUP BY c.customer_id, c.company_name, c.city
ORDER BY total_contract_sum DESC;

-- -----------------------------------------------------------------------------
-- Запрос 2. LEFT JOIN + COALESCE: все отделы и ФОТ + число активных сотрудников
-- -----------------------------------------------------------------------------
SELECT
    d.code,
    d.name                                                  AS department_name,
    COUNT(e.employee_id)                                    AS active_staff_count,
    COALESCE(SUM(e.salary), 0.00)                           AS monthly_payroll,
    COALESCE(ROUND(AVG(e.salary), 2), 0.00)                 AS avg_salary
FROM departments d
LEFT JOIN employees e
       ON e.department_id = d.department_id
      AND e.status = 'active'
GROUP BY d.department_id, d.code, d.name
ORDER BY monthly_payroll DESC;

-- -----------------------------------------------------------------------------
-- Запрос 3. GROUP BY + HAVING: проекты с высокой долей субподряда (> 15% бюджета)
-- -----------------------------------------------------------------------------
SELECT
    p.project_code,
    p.title,
    p.budget,
    SUM(sw.cost)                                            AS subcontract_total,
    ROUND(SUM(sw.cost) * 100.0 / p.budget, 2)               AS subcontract_share_pct
FROM projects p
INNER JOIN subcontractor_works sw ON sw.project_id = p.project_id
GROUP BY p.project_id, p.project_code, p.title, p.budget
HAVING SUM(sw.cost) > p.budget * 0.15
ORDER BY subcontract_share_pct DESC;

-- -----------------------------------------------------------------------------
-- Запрос 4. Коррелированный подзапрос: сотрудники с зарплатой выше средней по отделу
-- -----------------------------------------------------------------------------
SELECT
    e.full_name,
    d.name                                                  AS department_name,
    e.position,
    e.salary,
    ROUND((
        SELECT AVG(e2.salary)
        FROM employees e2
        WHERE e2.department_id = e.department_id
          AND e2.status <> 'dismissed'
    ), 2)                                                   AS dept_avg_salary
FROM employees e
INNER JOIN departments d ON d.department_id = e.department_id
WHERE e.salary > (
    SELECT AVG(e3.salary)
    FROM employees e3
    WHERE e3.department_id = e.department_id
      AND e3.status <> 'dismissed'
)
ORDER BY d.name, e.salary DESC;

-- -----------------------------------------------------------------------------
-- Запрос 5. Оконная функция RANK(): рейтинг проектов по бюджету внутри типа объекта
-- -----------------------------------------------------------------------------
SELECT
    o.object_type,
    p.project_code,
    p.title,
    p.budget,
    RANK() OVER (PARTITION BY o.object_type ORDER BY p.budget DESC) AS budget_rank_in_type
FROM projects p
INNER JOIN objects o ON o.object_id = p.object_id
ORDER BY o.object_type, budget_rank_in_type;

-- -----------------------------------------------------------------------------
-- Запрос 6. Оконная функция ROW_NUMBER(): самая срочная активная задача на каждого инженера
-- -----------------------------------------------------------------------------
WITH ranked_tasks AS (
    SELECT
        t.task_id,
        t.assignee_id,
        e.full_name,
        p.project_code,
        t.title AS task_title,
        t.priority,
        t.due_date,
        ROW_NUMBER() OVER (
            PARTITION BY t.assignee_id
            ORDER BY FIELD(t.priority, 'critical', 'high', 'medium', 'low'), t.due_date ASC
        ) AS rn
    FROM tasks t
    INNER JOIN employees e ON e.employee_id = t.assignee_id
    INNER JOIN projects p  ON p.project_id  = t.project_id
    WHERE t.status IN ('todo', 'in_progress', 'review')
)
SELECT
    full_name,
    project_code,
    task_title,
    priority,
    due_date
FROM ranked_tasks
WHERE rn = 1
ORDER BY due_date ASC;

-- -----------------------------------------------------------------------------
-- Запрос 7. Оконная функция SUM() OVER: накопительный итог подписанных договоров по дате
-- -----------------------------------------------------------------------------
SELECT
    ct.signed_date,
    ct.contract_number,
    c.company_name,
    ct.amount,
    SUM(ct.amount) OVER (
        ORDER BY ct.signed_date ASC, ct.contract_id ASC
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS cumulative_revenue
FROM contracts ct
INNER JOIN customers c ON c.customer_id = ct.customer_id
WHERE ct.payment_status <> 'terminated'
ORDER BY ct.signed_date ASC;

-- -----------------------------------------------------------------------------
-- Запрос 8. Многоуровневый CTE: рентабельность проектов (бюджет минус субподряд и аренда)
-- -----------------------------------------------------------------------------
WITH subcontract_totals AS (
    SELECT project_id, SUM(cost) AS sub_cost
    FROM subcontractor_works
    GROUP BY project_id
),
equipment_totals AS (
    SELECT
        pe.project_id,
        SUM(
            (DATEDIFF(COALESCE(pe.assigned_until, CURDATE()), pe.assigned_from) + 1) * eq.daily_rate
        ) AS equip_cost
    FROM project_equipment pe
    INNER JOIN equipment eq ON eq.equipment_id = pe.equipment_id
    GROUP BY pe.project_id
)
SELECT
    p.project_code,
    p.title,
    p.budget,
    COALESCE(st.sub_cost, 0.00)                                        AS subcontract_cost,
    COALESCE(et.equip_cost, 0.00)                                      AS equipment_cost,
    p.budget - COALESCE(st.sub_cost, 0.00) - COALESCE(et.equip_cost, 0.00) AS net_margin
FROM projects p
LEFT JOIN subcontract_totals st ON st.project_id = p.project_id
LEFT JOIN equipment_totals   et ON et.project_id = p.project_id
ORDER BY net_margin DESC;

-- -----------------------------------------------------------------------------
-- Запрос 9. Рекурсивный CTE: иерархия подчинённости (Руководитель -> Сотрудники)
-- -----------------------------------------------------------------------------
WITH RECURSIVE org_tree AS (
    SELECT
        employee_id,
        manager_id,
        full_name,
        position,
        0 AS level,
        CAST(full_name AS CHAR(500)) AS hierarchy_path
    FROM employees
    WHERE manager_id IS NULL

    UNION ALL

    SELECT
        e.employee_id,
        e.manager_id,
        e.full_name,
        e.position,
        ot.level + 1,
        CONCAT(ot.hierarchy_path, ' -> ', e.full_name)
    FROM employees e
    INNER JOIN org_tree ot ON ot.employee_id = e.manager_id
)
SELECT level, full_name, position, hierarchy_path
FROM org_tree
ORDER BY hierarchy_path;

-- -----------------------------------------------------------------------------
-- Запрос 10. Анализ точности оценок задач (план vs факт часов по проектам)
-- -----------------------------------------------------------------------------
SELECT
    p.project_code,
    COUNT(t.task_id)                                              AS tasks_cnt,
    SUM(t.estimated_hours)                                        AS planned_hours,
    SUM(t.actual_hours)                                           AS logged_hours,
    ROUND(SUM(t.actual_hours) - SUM(t.estimated_hours), 2)        AS hours_variance,
    ROUND(SUM(t.actual_hours) * 100.0 / NULLIF(SUM(t.estimated_hours), 0), 1) AS burn_rate_pct
FROM projects p
INNER JOIN tasks t ON t.project_id = p.project_id
WHERE t.status <> 'cancelled'
GROUP BY p.project_id, p.project_code
ORDER BY burn_rate_pct DESC;

-- -----------------------------------------------------------------------------
-- Запрос 11. Поиск оборудования, которое сейчас свободно или в ремонте и не выдано
-- -----------------------------------------------------------------------------
SELECT
    eq.inventory_no,
    eq.name,
    eq.category,
    eq.condition_state,
    eq.daily_rate
FROM equipment eq
WHERE NOT EXISTS (
    SELECT 1
    FROM project_equipment pe
    WHERE pe.equipment_id = eq.equipment_id
      AND CURDATE() BETWEEN pe.assigned_from AND COALESCE(pe.assigned_until, '9999-12-31')
)
ORDER BY eq.category, eq.inventory_no;

-- -----------------------------------------------------------------------------
-- Запрос 12. РАЗБОР ОПТИМИЗАЦИИ ЧЕРЕЗ EXPLAIN / EXPLAIN ANALYZE
-- Задача: найти все открытые задачи высокого/критического приоритета,
--         просроченные к заданной дате (типичный запрос дашборда руководителя).
-- -----------------------------------------------------------------------------

-- ШАГ 1: Смотрим план выполнения ДО добавления составного индекса.
-- В таблице tasks есть только индексы (project_id, status) и (assignee_id, status).
-- Ожидаемый план: type = ALL (Full Table Scan) + Using where + Using filesort.
EXPLAIN
SELECT task_id, project_id, assignee_id, title, priority, due_date
FROM tasks
WHERE status IN ('todo', 'in_progress', 'review')
  AND priority IN ('high', 'critical')
  AND due_date < '2026-06-01'
ORDER BY due_date ASC;

-- В MySQL 8.0.18+ можно получить реальное время выполнения и число прочитанных строк:
-- EXPLAIN ANALYZE
-- SELECT task_id, project_id, assignee_id, title, priority, due_date
-- FROM tasks
-- WHERE status IN ('todo', 'in_progress', 'review')
--   AND priority IN ('high', 'critical')
--   AND due_date < '2026-06-01'
-- ORDER BY due_date ASC;

-- ШАГ 2: Добавляем составной индекс с учётом селективности и диапазонного поля (ESR rule):
-- Equality / IN колонки (status, priority) ставим перед Range-колонкой (due_date).
CREATE INDEX idx_tasks_status_priority_due
    ON tasks (status, priority, due_date);

-- ШАГ 3: Повторно проверяем план выполнения ПОСЛЕ добавления индекса.
-- Ожидаемый план: type = range, key = idx_tasks_status_priority_due,
--                 Extra = Using index condition (значительно меньше просмотренных строк).
EXPLAIN
SELECT task_id, project_id, assignee_id, title, priority, due_date
FROM tasks
WHERE status IN ('todo', 'in_progress', 'review')
  AND priority IN ('high', 'critical')
  AND due_date < '2026-06-01'
ORDER BY due_date ASC;
