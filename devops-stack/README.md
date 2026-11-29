# DevOps Stack — Docker Compose + Nginx Reverse Proxy + GitHub Actions CI

Проект объединяет два внутренних микросервиса (`helpdesk-api` и `sysmonitor-api`) за единым обратным прокси **Nginx** в изолированной bridge-сети Docker с проверками состояния (`healthcheck`), постоянными томами (`named volumes`) и примером CI-пайплайна **GitHub Actions**.

## Архитектура стека

```mermaid
flowchart LR
    Client["Браузер / Пользователь<br/>http://localhost:8080"]
    Nginx["Nginx Reverse Proxy<br/>(nginx:1.27-alpine)<br/>Порт 8080 -> 80"]
    HD["helpdesk-api<br/>(FastAPI :8000)"]
    SM["sysmonitor-api<br/>(FastAPI :8001)"]
    Vol1[("Volume: helpdesk_data<br/>SQLite helpdesk.db")]
    Vol2[("Volume: sysmonitor_data<br/>SQLite metrics.db")]

    Client --> Nginx
    Nginx -->|"/ -> index.html"| Nginx
    Nginx -->|"/helpdesk/*"| HD
    Nginx -->|"/monitor/*"| SM
    HD --- Vol1
    SM --- Vol2
```

## Состав файлов

- `docker-compose.yml` — оркестрация `helpdesk-api`, `sysmonitor-api` и `nginx` с `depends_on: condition: service_healthy`, внутренней сетью `office_infra_bridge` и `named volumes`.
- `nginx/default.conf` — конфигурация reverse proxy (маршрутизация `/helpdesk/`, `/monitor/`, `/`, `/nginx-health`, заголовки безопасности и прокси-заголовки).
- `nginx/index.html` — веб-дашборд инфраструктуры со ссылками на Swagger UI обоих сервисов и живой проверкой `/health` и `/metrics`.
- `ci-workflow-example.yml` — готовый GitHub Actions workflow: прогон `pytest` для Python API, сборка C# `.NET 10` (`NetAdminScanner`), проверка Bash (`bash -n` + `shellcheck`), валидация SQL и `docker compose config`.

## Запуск стека

```bash
cd devops-stack

# 1. Проверить корректность конфигурации Docker Compose
docker compose config

# 2. Собрать образы и запустить все контейнеры в фоне
docker compose up --build -d

# 3. Проверить статус контейнеров и healthchecks
docker compose ps
```

После запуска сервисы доступны по адресам:
- **Дашборд инфраструктуры:** `http://localhost:8080/`
- **HelpDesk API (Swagger):** `http://localhost:8080/helpdesk/docs`
- **SysMonitor API (Swagger):** `http://localhost:8080/monitor/docs`
- **Системные метрики:** `http://localhost:8080/monitor/metrics`

### Остановка и очистка

```bash
# Остановить контейнеры (данные в named volumes сохраняются)
docker compose down

# Остановить и удалить тома БД
docker compose down -v
```
