-- =============================================================================
-- Проект: База данных проектной организации (MySQL 8.0+)
-- Файл:   01_schema.sql
-- Описание: Нормализованная схема (3НФ), 12 таблиц, ограничения целостности,
--           внешние ключи (CASCADE / RESTRICT / SET NULL), CHECK-ограничения
--           и составные индексы для типовых рабочих нагрузок.
-- =============================================================================

DROP DATABASE IF EXISTS project_org_db;
CREATE DATABASE project_org_db
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_0900_ai_ci;

USE project_org_db;

-- -----------------------------------------------------------------------------
-- 1. Отделы организации (departments)
-- -----------------------------------------------------------------------------
CREATE TABLE departments (
    department_id   INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    code            VARCHAR(16)     NOT NULL,
    name            VARCHAR(120)    NOT NULL,
    location        VARCHAR(120)    NULL,
    budget_limit    DECIMAL(12, 2)  NOT NULL DEFAULT 0.00,
    created_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (department_id),
    UNIQUE KEY uq_departments_code (code),
    UNIQUE KEY uq_departments_name (name),
    CONSTRAINT chk_departments_budget CHECK (budget_limit >= 0)
) ENGINE=InnoDB COMMENT='Структурные подразделения проектной организации';

-- -----------------------------------------------------------------------------
-- 2. Сотрудники (employees)
-- -----------------------------------------------------------------------------
CREATE TABLE employees (
    employee_id     INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    department_id   INT UNSIGNED    NOT NULL,
    manager_id      INT UNSIGNED    NULL,
    full_name       VARCHAR(150)    NOT NULL,
    position        VARCHAR(100)    NOT NULL,
    email           VARCHAR(120)    NOT NULL,
    phone           VARCHAR(30)     NULL,
    hire_date       DATE            NOT NULL,
    salary          DECIMAL(12, 2)  NOT NULL,
    status          ENUM('active', 'vacation', 'dismissed') NOT NULL DEFAULT 'active',
    created_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (employee_id),
    UNIQUE KEY uq_employees_email (email),
    KEY idx_employees_dept_status (department_id, status),
    KEY idx_employees_manager (manager_id),
    CONSTRAINT fk_employees_department
        FOREIGN KEY (department_id) REFERENCES departments (department_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_employees_manager
        FOREIGN KEY (manager_id) REFERENCES employees (employee_id)
        ON DELETE SET NULL ON UPDATE CASCADE,
    CONSTRAINT chk_employees_salary CHECK (salary > 0)
) ENGINE=InnoDB COMMENT='Штатные сотрудники и инженеры';

-- -----------------------------------------------------------------------------
-- 3. Заказчики (customers)
-- -----------------------------------------------------------------------------
CREATE TABLE customers (
    customer_id     INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    company_name    VARCHAR(180)    NOT NULL,
    inn             CHAR(10)        NOT NULL,
    contact_person  VARCHAR(150)    NOT NULL,
    email           VARCHAR(120)    NOT NULL,
    phone           VARCHAR(30)     NOT NULL,
    city            VARCHAR(80)     NOT NULL,
    created_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (customer_id),
    UNIQUE KEY uq_customers_inn (inn),
    KEY idx_customers_city (city),
    CONSTRAINT chk_customers_inn_len CHECK (CHAR_LENGTH(inn) = 10)
) ENGINE=InnoDB COMMENT='Заказчики проектно-изыскательских работ';

-- -----------------------------------------------------------------------------
-- 4. Объекты проектирования / строительства (objects)
-- -----------------------------------------------------------------------------
CREATE TABLE objects (
    object_id       INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    customer_id     INT UNSIGNED    NOT NULL,
    name            VARCHAR(180)    NOT NULL,
    object_type     ENUM('residential', 'industrial', 'commercial', 'infrastructure') NOT NULL,
    address         VARCHAR(255)    NOT NULL,
    area_sqm        DECIMAL(12, 2)  NOT NULL,
    created_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (object_id),
    KEY idx_objects_customer_type (customer_id, object_type),
    CONSTRAINT fk_objects_customer
        FOREIGN KEY (customer_id) REFERENCES customers (customer_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT chk_objects_area CHECK (area_sqm > 0)
) ENGINE=InnoDB COMMENT='Объекты недвижимости и инфраструктуры заказчиков';

-- -----------------------------------------------------------------------------
-- 5. Проекты (projects)
-- -----------------------------------------------------------------------------
CREATE TABLE projects (
    project_id      INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    project_code    VARCHAR(24)     NOT NULL,
    object_id       INT UNSIGNED    NOT NULL,
    lead_engineer_id INT UNSIGNED   NULL,
    title           VARCHAR(200)    NOT NULL,
    status          ENUM('planned', 'in_progress', 'on_hold', 'completed', 'cancelled') NOT NULL DEFAULT 'planned',
    priority        ENUM('low', 'medium', 'high', 'critical') NOT NULL DEFAULT 'medium',
    budget          DECIMAL(12, 2)  NOT NULL,
    start_date      DATE            NOT NULL,
    end_date        DATE            NULL,
    created_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (project_id),
    UNIQUE KEY uq_projects_code (project_code),
    KEY idx_projects_status_dates (status, start_date, end_date),
    KEY idx_projects_lead_status (lead_engineer_id, status),
    KEY idx_projects_object (object_id),
    CONSTRAINT fk_projects_object
        FOREIGN KEY (object_id) REFERENCES objects (object_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_projects_lead_engineer
        FOREIGN KEY (lead_engineer_id) REFERENCES employees (employee_id)
        ON DELETE SET NULL ON UPDATE CASCADE,
    CONSTRAINT chk_projects_budget CHECK (budget >= 0),
    CONSTRAINT chk_projects_dates CHECK (end_date IS NULL OR end_date >= start_date)
) ENGINE=InnoDB COMMENT='Инженерные и архитектурные проекты';

-- -----------------------------------------------------------------------------
-- 6. Договоры (contracts)
-- -----------------------------------------------------------------------------
CREATE TABLE contracts (
    contract_id     INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    contract_number VARCHAR(40)     NOT NULL,
    project_id      INT UNSIGNED    NOT NULL,
    customer_id     INT UNSIGNED    NOT NULL,
    signed_date     DATE            NOT NULL,
    amount          DECIMAL(12, 2)  NOT NULL,
    payment_status  ENUM('draft', 'signed', 'partially_paid', 'paid', 'terminated') NOT NULL DEFAULT 'draft',
    created_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (contract_id),
    UNIQUE KEY uq_contracts_number (contract_number),
    KEY idx_contracts_project (project_id),
    KEY idx_contracts_customer_status (customer_id, payment_status),
    CONSTRAINT fk_contracts_project
        FOREIGN KEY (project_id) REFERENCES projects (project_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_contracts_customer
        FOREIGN KEY (customer_id) REFERENCES customers (customer_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT chk_contracts_amount CHECK (amount > 0)
) ENGINE=InnoDB COMMENT='Договоры на выполнение проектных работ';

-- -----------------------------------------------------------------------------
-- 7. Проектная документация (documents)
-- -----------------------------------------------------------------------------
CREATE TABLE documents (
    document_id     INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    project_id      INT UNSIGNED    NOT NULL,
    author_id       INT UNSIGNED    NULL,
    doc_code        VARCHAR(40)     NOT NULL,
    title           VARCHAR(200)    NOT NULL,
    doc_type        ENUM('blueprint', 'specification', 'estimate', 'report', 'permit') NOT NULL,
    version         VARCHAR(16)     NOT NULL DEFAULT '1.0',
    approval_status ENUM('draft', 'in_review', 'approved', 'rejected') NOT NULL DEFAULT 'draft',
    file_path       VARCHAR(255)    NOT NULL,
    uploaded_at     TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (document_id),
    UNIQUE KEY uq_documents_project_code_ver (project_id, doc_code, version),
    KEY idx_documents_project_status (project_id, approval_status),
    KEY idx_documents_author (author_id),
    CONSTRAINT fk_documents_project
        FOREIGN KEY (project_id) REFERENCES projects (project_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_documents_author
        FOREIGN KEY (author_id) REFERENCES employees (employee_id)
        ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB COMMENT='Реестр чертежей, смет и согласований по проектам';

-- -----------------------------------------------------------------------------
-- 8. Оборудование и лицензии (equipment)
-- -----------------------------------------------------------------------------
CREATE TABLE equipment (
    equipment_id    INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    inventory_no    VARCHAR(32)     NOT NULL,
    name            VARCHAR(150)    NOT NULL,
    category        ENUM('geodesy', 'cad_workstation', 'plotter', 'measurement', 'software_license') NOT NULL,
    purchase_date   DATE            NOT NULL,
    daily_rate      DECIMAL(12, 2)  NOT NULL DEFAULT 0.00,
    condition_state ENUM('available', 'in_use', 'maintenance', 'retired') NOT NULL DEFAULT 'available',
    PRIMARY KEY (equipment_id),
    UNIQUE KEY uq_equipment_inventory (inventory_no),
    KEY idx_equipment_category_state (category, condition_state),
    CONSTRAINT chk_equipment_rate CHECK (daily_rate >= 0)
) ENGINE=InnoDB COMMENT='Инженерное оборудование, плоттеры и рабочие станции';

-- -----------------------------------------------------------------------------
-- 9. Выдача оборудования на проекты — связь M:N (project_equipment)
-- -----------------------------------------------------------------------------
CREATE TABLE project_equipment (
    allocation_id   INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    project_id      INT UNSIGNED    NOT NULL,
    equipment_id    INT UNSIGNED    NOT NULL,
    assigned_by     INT UNSIGNED    NULL,
    assigned_from   DATE            NOT NULL,
    assigned_until  DATE            NULL,
    notes           VARCHAR(255)    NULL,
    PRIMARY KEY (allocation_id),
    KEY idx_pe_project_dates (project_id, assigned_from),
    KEY idx_pe_equipment_dates (equipment_id, assigned_from, assigned_until),
    CONSTRAINT fk_pe_project
        FOREIGN KEY (project_id) REFERENCES projects (project_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_pe_equipment
        FOREIGN KEY (equipment_id) REFERENCES equipment (equipment_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_pe_assigned_by
        FOREIGN KEY (assigned_by) REFERENCES employees (employee_id)
        ON DELETE SET NULL ON UPDATE CASCADE,
    CONSTRAINT chk_pe_dates CHECK (assigned_until IS NULL OR assigned_until >= assigned_from)
) ENGINE=InnoDB COMMENT='Распределение оборудования по проектам';

-- -----------------------------------------------------------------------------
-- 10. Субподрядные работы (subcontractor_works)
-- -----------------------------------------------------------------------------
CREATE TABLE subcontractor_works (
    subwork_id      INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    project_id      INT UNSIGNED    NOT NULL,
    contractor_name VARCHAR(180)    NOT NULL,
    work_scope      VARCHAR(255)    NOT NULL,
    cost            DECIMAL(12, 2)  NOT NULL,
    due_date        DATE            NOT NULL,
    status          ENUM('planned', 'in_progress', 'accepted', 'disputed') NOT NULL DEFAULT 'planned',
    created_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (subwork_id),
    KEY idx_subworks_project_status (project_id, status),
    CONSTRAINT fk_subworks_project
        FOREIGN KEY (project_id) REFERENCES projects (project_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT chk_subworks_cost CHECK (cost > 0)
) ENGINE=InnoDB COMMENT='Работы сторонних субподрядных организаций';

-- -----------------------------------------------------------------------------
-- 11. Задачи по проектам (tasks)
-- -----------------------------------------------------------------------------
CREATE TABLE tasks (
    task_id         INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    project_id      INT UNSIGNED    NOT NULL,
    assignee_id     INT UNSIGNED    NULL,
    title           VARCHAR(200)    NOT NULL,
    status          ENUM('todo', 'in_progress', 'review', 'done', 'cancelled') NOT NULL DEFAULT 'todo',
    priority        ENUM('low', 'medium', 'high', 'critical') NOT NULL DEFAULT 'medium',
    estimated_hours DECIMAL(6, 2)   NOT NULL DEFAULT 8.00,
    actual_hours    DECIMAL(6, 2)   NOT NULL DEFAULT 0.00,
    due_date        DATE            NOT NULL,
    completed_at    TIMESTAMP       NULL,
    created_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (task_id),
    KEY idx_tasks_project_status (project_id, status),
    KEY idx_tasks_assignee_status (assignee_id, status),
    -- Составной индекс для поиска просроченных задач добавляется отдельно в 05_analytics_queries.sql
    -- для наглядной демонстрации оптимизации через EXPLAIN ANALYZE
    CONSTRAINT fk_tasks_project
        FOREIGN KEY (project_id) REFERENCES projects (project_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_tasks_assignee
        FOREIGN KEY (assignee_id) REFERENCES employees (employee_id)
        ON DELETE SET NULL ON UPDATE CASCADE,
    CONSTRAINT chk_tasks_hours CHECK (estimated_hours > 0 AND actual_hours >= 0)
) ENGINE=InnoDB COMMENT='Оперативные задачи инженеров внутри проектов';

-- -----------------------------------------------------------------------------
-- 12. Журнал аудита изменений (audit_log)
-- -----------------------------------------------------------------------------
CREATE TABLE audit_log (
    audit_id        BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    table_name      VARCHAR(64)     NOT NULL,
    record_id       INT UNSIGNED    NOT NULL,
    action_type     ENUM('INSERT', 'UPDATE', 'DELETE') NOT NULL,
    changed_by      VARCHAR(128)    NOT NULL,
    changed_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    old_data        JSON            NULL,
    new_data        JSON            NULL,
    PRIMARY KEY (audit_id),
    KEY idx_audit_table_record (table_name, record_id),
    KEY idx_audit_changed_at (changed_at)
) ENGINE=InnoDB COMMENT='Журнал аудита DML-операций (заполняется триггерами)';
