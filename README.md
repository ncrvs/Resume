# Проекты и учебные работы

Репозиторий с проектами по системному администрированию, сетям, базам данных и backend-разработке.

## Проекты

### Администрирование и сети
- [`sysadmin-scripts/`](./sysadmin-scripts/) — скрипты на PowerShell и Bash для автоматизации (создание пользователей из CSV, бэкапы с ротацией и SHA-256, HTML-отчёт по состоянию Windows, анализ логов Nginx/SSH), конфиги systemd, Nginx и cron.
- [`office-network-design/`](./office-network-design/) — схема и конфиги сети небольшого офиса (~50 рабочих мест): VLSM-подсети, 5 VLAN (802.1Q), Cisco IOS (Router-on-a-Stick, DHCP, NAT, ACL, QoS для VoIP), WireGuard VPN и зона BIND9 DNS.
- [`NetAdminScanner/`](./NetAdminScanner/) — консольная утилита на C# (.NET 10) для диагностики сети: DNS-резолвинг, ICMP ping со статистикой, параллельное сканирование TCP-портов, ping-sweep подсети `/24`, экспорт в JSON.
- [`sysmonitor-api/`](./sysmonitor-api/) — сервис мониторинга ПК/сервера на Python (FastAPI + psutil + SQLite): метрики CPU/RAM/дисков/сети, топ процессов, история снимков и вывод в формате Prometheus.

### Базы данных
- [`mysql-dba-project/`](./mysql-dba-project/) — база данных проектной организации на MySQL 8 (12 таблиц в 3НФ): ER-диаграмма, триггеры аудита, представления, хранимые процедуры с транзакциями, аналитические запросы, разбор `EXPLAIN`, роли и скрипты бэкапа `mysqldump`.
- [`sql database/`](./sql%20database/) и [`sql database 2/`](./sql%20database%202/) — дампы учебных баз данных MySQL.
- [`er model/`](./er%20model/) — отчёты по логической и физической ER-моделям (ERwin).

### Разработка и веб
- [`helpdesk-api/`](./helpdesk-api/) — REST API для заявок техподдержки на FastAPI + SQLite + Pydantic: CRUD, фильтрация, аудит смены статусов, статистика, автотесты и Dockerfile.
- [`python-http-server/`](./python-http-server/) — многопоточный HTTP-сервер на стандартной библиотеке Python (`http.server`) без фреймворков.
- [`php work/`](./php%20work/) — CRM-панель тату-салона на PHP (PDO) + MySQL с авторизацией, bcrypt, CSRF-защитой и CRUD-модулями.
- [`c# work/`](./c%23%20work/) — десктопное приложение на C# WPF.
- [`website/`](./website/) — многостраничный сайт студии BLACK INK (HTML5, CSS3, адаптивная вёрстка).

### Инфраструктура и Git
- [`devops-stack/`](./devops-stack/) — Docker Compose стек (`helpdesk-api` + `sysmonitor-api` + Nginx reverse proxy) и пример workflow для GitHub Actions.
- [`git work/`](./git%20work/) — практические работы по Git (ветки, конфликты слияния, revert, submodules, Git LFS).

## Запуск основных сервисов

Через Docker Compose:
```bash
cd devops-stack
docker compose up --build
```

Локально:
```bash
# HelpDesk API
cd helpdesk-api
pip install -r requirements.txt
uvicorn main:app --reload --port 8000

# SysMonitor API
cd sysmonitor-api
pip install -r requirements.txt
uvicorn main:app --reload --port 8001

# NetAdminScanner
cd NetAdminScanner
dotnet run --project NetAdminScanner -- --host 8.8.8.8 --ports 53,80,443
```
