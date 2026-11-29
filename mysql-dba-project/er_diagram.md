# ER-диаграмма и нормализация БД проектной организации (`project_org_db`)

## 1. Логическая и физическая ER-диаграмма

```mermaid
erDiagram
    departments ||--o{ employees : "contains"
    employees |o--o{ employees : "manages"
    customers ||--o{ objects : "owns"
    objects ||--o{ projects : "has"
    employees |o--o{ projects : "leads"
    projects ||--o{ contracts : "governed_by"
    customers ||--o{ contracts : "signs"
    projects ||--o{ documents : "produces"
    employees |o--o{ documents : "authors"
    projects ||--o{ project_equipment : "allocates"
    equipment ||--o{ project_equipment : "assigned_in"
    employees |o--o{ project_equipment : "approves"
    projects ||--o{ subcontractor_works : "outsources"
    projects ||--o{ tasks : "decomposed_into"
    employees |o--o{ tasks : "executes"

    departments {
        INT department_id PK
        VARCHAR code UK
        VARCHAR name UK
        VARCHAR location
        DECIMAL budget_limit
        TIMESTAMP created_at
    }

    employees {
        INT employee_id PK
        INT department_id FK
        INT manager_id FK
        VARCHAR full_name
        VARCHAR position
        VARCHAR email UK
        DATE hire_date
        DECIMAL salary
        ENUM status
    }

    customers {
        INT customer_id PK
        VARCHAR company_name
        CHAR inn UK
        VARCHAR contact_person
        VARCHAR email
        VARCHAR phone
        VARCHAR city
    }

    objects {
        INT object_id PK
        INT customer_id FK
        VARCHAR name
        ENUM object_type
        VARCHAR address
        DECIMAL area_sqm
    }

    projects {
        INT project_id PK
        VARCHAR project_code UK
        INT object_id FK
        INT lead_engineer_id FK
        VARCHAR title
        ENUM status
        ENUM priority
        DECIMAL budget
        DATE start_date
        DATE end_date
    }

    contracts {
        INT contract_id PK
        VARCHAR contract_number UK
        INT project_id FK
        INT customer_id FK
        DATE signed_date
        DECIMAL amount
        ENUM payment_status
    }

    documents {
        INT document_id PK
        INT project_id FK
        INT author_id FK
        VARCHAR doc_code
        VARCHAR title
        ENUM doc_type
        VARCHAR version
        ENUM approval_status
        VARCHAR file_path
    }

    equipment {
        INT equipment_id PK
        VARCHAR inventory_no UK
        VARCHAR name
        ENUM category
        DATE purchase_date
        DECIMAL daily_rate
        ENUM condition_state
    }

    project_equipment {
        INT allocation_id PK
        INT project_id FK
        INT equipment_id FK
        INT assigned_by FK
        DATE assigned_from
        DATE assigned_until
    }

    subcontractor_works {
        INT subwork_id PK
        INT project_id FK
        VARCHAR contractor_name
        VARCHAR work_scope
        DECIMAL cost
        DATE due_date
        ENUM status
    }

    tasks {
        INT task_id PK
        INT project_id FK
        INT assignee_id FK
        VARCHAR title
        ENUM status
        ENUM priority
        DECIMAL estimated_hours
        DECIMAL actual_hours
        DATE due_date
        TIMESTAMP completed_at
    }

    audit_log {
        BIGINT audit_id PK
        VARCHAR table_name
        INT record_id
        ENUM action_type
        VARCHAR changed_by
        TIMESTAMP changed_at
        JSON old_data
        JSON new_data
    }
```

## 2. Описание связей и правил ссылочной целостности

| Связь | Кардинальность | Политика `ON DELETE` | Обоснование |
|---|---|---|---|
| `departments` → `employees` | 1 : N | `RESTRICT` | Нельзя удалить отдел, пока в нём числятся сотрудники |
| `employees` → `employees` (`manager_id`) | 1 : N (рекурсия) | `SET NULL` | При удалении руководителя подчинённые остаются в системе без руководителя |
| `customers` → `objects` | 1 : N | `RESTRICT` | Объекты и договоры защищают карточку заказчика от случайного удаления |
| `objects` → `projects` | 1 : N | `RESTRICT` | Нельзя удалить объект, по которому ведутся проектные работы |
| `projects` → `documents`, `tasks`, `subcontractor_works`, `project_equipment` | 1 : N | `CASCADE` | Дочерние артефакты не имеют смысла вне своего проекта |
| `equipment` → `project_equipment` | 1 : N (через M:N) | `RESTRICT` | Нельзя удалить оборудование с активной историей выдач |
| `employees` → `projects` / `tasks` / `documents` | 1 : N | `SET NULL` | История проектов, задач и чертежей сохраняется даже при удалении сотрудника |

## 3. Обоснование нормализации (1НФ → 2НФ → 3НФ)

1. **Первая нормальная форма (1НФ):**
   - Все атрибуты атомарны: нет списков через запятую (оборудование вынесено в `project_equipment`, задачи — в `tasks`, субподряды — в `subcontractor_works`).
   - У каждой таблицы определён суррогатный первичный ключ (`AUTO_INCREMENT`).
2. **Вторая нормальная форма (2НФ):**
   - Так как во всех таблицах первичный ключ состоит из одного столбца (`*_id`), частичные функциональные зависимости невозможны.
   - Связь «многие-ко-многим» между `projects` и `equipment` реализована через ассоциативную сущность `project_equipment`, хранящую собственные атрибуты выдачи (`assigned_from`, `assigned_until`, `assigned_by`).
3. **Третья нормальная форма (3НФ):**
   - Устранены транзитивные зависимости: данные о заказчике (`company_name`, `inn`, `city`) не дублируются в `objects`, `projects` и `contracts` — хранятся только в `customers`.
   - Сведения об отделе (`name`, `location`, `budget_limit`) отделены от таблицы `employees` в таблицу `departments`.
   - Исключение — `audit_log`: намеренно хранит денормализованные JSON-снимки (`old_data`, `new_data`), чтобы история изменений оставалась неизменной даже после последующего редактирования или удаления сущностей.
