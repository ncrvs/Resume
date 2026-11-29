# HelpDesk Tickets API

REST API для приёма, обработки и аудита заявок технической поддержки на **FastAPI + SQLite + Pydantic v2**.

## Возможности

- Хранение заявок в реляционной БД **SQLite** (путь к файлу настраивается через `HELPDESK_DB_PATH`).
- Журнал аудита (`ticket_audit_log`) со связью `FOREIGN KEY ... ON DELETE CASCADE` — фиксируется каждое создание, обновление и закрытие заявки.
- Валидация входных и выходных данных на **Pydantic v2** (`TicketCreate`, `TicketUpdate`, `TicketResponse`, `AuditLogResponse`, `TicketStats`).
- Фильтрация по статусу, приоритету, полнотекстовый поиск (`search`) и пагинация (`limit`, `offset`).
- Агрегированная статистика заявок через SQL `GROUP BY`.
- Автоматическая документация OpenAPI / Swagger UI (`/docs`) и ReDoc (`/redoc`).
- Готовый `Dockerfile` и интеграционные тесты (`tests/test_api.py`).

## Структура проекта

```text
helpdesk-api/
├── main.py            # Эндпоинты FastAPI и lifecycle-инициализация БД
├── database.py        # Работа с SQLite, схема таблиц, индексы и аудит
├── models.py          # Pydantic v2 схемы запросов и ответов
├── requirements.txt   # Python-зависимости
├── Dockerfile         # Сборка Docker-образа
├── tests/
│   └── test_api.py    # Интеграционные тесты API
└── README.md
```

## Схема базы данных

- `tickets`: `id`, `user_name`, `pc_name`, `department`, `issue`, `priority` (`low` | `medium` | `high` | `critical`), `status` (`open` | `in_progress` | `resolved` | `closed`), `assignee`, `created_at`, `updated_at`.
- `ticket_audit_log`: `id`, `ticket_id` (FK -> `tickets.id`), `action`, `old_status`, `new_status`, `changed_at`.

## Запуск локально

```bash
pip install -r requirements.txt
uvicorn main:app --reload --port 8000
```

Документация Swagger будет доступна по адресу: `http://127.0.0.1:8000/docs`

### Запуск в Docker

```bash
docker build -t helpdesk-api .
docker run -p 8000:8000 -v helpdesk_data:/app/data helpdesk-api
```

### Запуск тестов

```bash
python -m unittest discover -s tests -v
# или при установленном pytest:
pytest -v
```

## Примеры запросов (curl)

### 1. Проверка работоспособности
```bash
curl http://127.0.0.1:8000/health
```

### 2. Создание заявки (201 Created)
```bash
curl -X POST http://127.0.0.1:8000/tickets \
  -H "Content-Type: application/json" \
  -d '{
    "user_name": "Анна Смирнова",
    "pc_name": "WS-ACC-01",
    "department": "Бухгалтерия",
    "issue": "Не подключается корпоративный VPN",
    "priority": "high"
  }'
```

### 3. Список заявок с фильтрами и пагинацией
```bash
curl "http://127.0.0.1:8000/tickets?status=open&priority=high&search=VPN&limit=10&offset=0"
```

### 4. Получение заявки по ID
```bash
curl http://127.0.0.1:8000/tickets/1
```

### 5. Частичное обновление заявки (статус, приоритет, исполнитель)
```bash
curl -X PATCH http://127.0.0.1:8000/tickets/1 \
  -H "Content-Type: application/json" \
  -d '{"status": "in_progress", "assignee": "Иван Петров"}'
```

### 6. Быстрое закрытие заявки
```bash
curl -X PUT http://127.0.0.1:8000/tickets/1/close
```

### 7. История изменений заявки (аудит)
```bash
curl http://127.0.0.1:8000/tickets/1/history
```

### 8. Статистика по статусам и приоритетам
```bash
curl http://127.0.0.1:8000/stats
```

### 9. Удаление заявки (204 No Content)
```bash
curl -X DELETE http://127.0.0.1:8000/tickets/1
```
