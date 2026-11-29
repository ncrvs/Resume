# SysAdmin Monitor API

Кроссплатформенный REST API для мониторинга состояния сервера/ПК на **FastAPI + psutil + SQLite** с поддержкой экспорта метрик в **Prometheus**.

## Возможности

- Кроссплатформенное определение системного диска (`os.path.abspath(os.sep)` — `C:\` на Windows, `/` на Linux/macOS).
- Настраиваемые пороги алертов через переменные окружения (`CPU_ALERT_THRESHOLD`, `RAM_ALERT_THRESHOLD`, `DISK_ALERT_THRESHOLD`).
- Детальные метрики: общий CPU и по ядрам, RAM + Swap, системный диск и смонтированные разделы, сетевые счётчики (bytes/packets sent & recv).
- Топ процессов по потреблению CPU или RAM (`GET /processes`).
- Хранение истории снимков метрик в **SQLite** (`metrics.db`, настраивается через `SYSMONITOR_DB_PATH`).
- Эндпоинт `/metrics/prometheus` в plain-text формате Prometheus для интеграции с Grafana/Prometheus.

## Переменные окружения

| Переменная | Значение по умолчанию | Описание |
|---|---|---|
| `CPU_ALERT_THRESHOLD` | `85` | Порог предупреждения по загрузке CPU (%) |
| `RAM_ALERT_THRESHOLD` | `90` | Порог предупреждения по загрузке RAM (%) |
| `DISK_ALERT_THRESHOLD` | `90` | Порог предупреждения по заполненности диска (%) |
| `SYSMONITOR_DB_PATH` | `./metrics.db` | Путь к файлу SQLite для истории снимков |

## Запуск локально

```bash
pip install -r requirements.txt
uvicorn main:app --reload --port 8001
```

Swagger UI: `http://127.0.0.1:8001/docs`

### Запуск в Docker

```bash
docker build -t sysmonitor-api .
docker run -p 8001:8001 -e CPU_ALERT_THRESHOLD=80 sysmonitor-api
```

### Запуск тестов

```bash
python -m unittest discover -s tests -v
```

## Примеры запросов (curl)

```bash
# Проверка статуса, ОС и uptime
curl http://127.0.0.1:8001/health

# Полный срез метрик и алертов
curl http://127.0.0.1:8001/metrics

# Топ-5 процессов по памяти
curl "http://127.0.0.1:8001/processes?limit=5&sort_by=ram"

# Сохранить снимок метрик в SQLite
curl -X POST http://127.0.0.1:8001/metrics/snapshot

# Прочитать историю последних 20 снимков
curl "http://127.0.0.1:8001/metrics/history?limit=20"

# Метрики для Prometheus
curl http://127.0.0.1:8001/metrics/prometheus
```
