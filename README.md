# Проекты и учебные работы

Ярослав Шепель — проекты по системному администрированию, сетям, базам данных и backend-разработке.

## Основные проекты

| Проект | Стек | Описание |
|---|---|---|
| [`SysAdminToolbox/`](./SysAdminToolbox/) | C#, WPF, .NET 10, MVVM | Десктопное приложение для диагностики Windows: мониторинг CPU/RAM/дисков/сетевых адаптеров, DNS/ICMP/TCP-сканер портов, просмотр и управление службами Windows, локальный журнал заявок с экспортом в JSON и CSV. |
| [`sysadmin-scripts/`](./sysadmin-scripts/) | PowerShell, Bash, systemd, Nginx | Скрипты автоматизации Windows и Linux: массовое создание пользователей из CSV, резервное копирование с ротацией и SHA-256, HTML-отчёт состояния ОС, диагностика сети, анализ логов Nginx и SSH. |
| [`office-network-design/`](./office-network-design/) | TCP/IP, VLSM, VLAN 802.1Q, Cisco IOS, WireGuard, BIND9 | Проект сети небольшого офиса (~50 рабочих мест): схема топологии, 5 VLAN, конфиги маршрутизатора (Router-on-a-Stick, DHCP, NAT, ACL, QoS), L2-коммутатора, VPN WireGuard и DNS-зоны. |
| [`mysql-dba-project/`](./mysql-dba-project/) | MySQL 8, 3НФ, Triggers, Views, Procedures, `mysqldump` | База данных проектной организации (12 таблиц): ER-диаграмма, триггеры аудита изменений в JSON, хранимые процедуры с транзакциями, аналитические SQL-запросы, планы `EXPLAIN`, роли доступа и скрипты бэкапа. |
| [`helpdesk-api/`](./helpdesk-api/) | Python, FastAPI, Pydantic, SQLite, Docker | REST API для учёта заявок техподдержки: CRUD, фильтрация, аудит смены статусов, статистика через `GROUP BY` и автотесты. |
| [`sysmonitor-api/`](./sysmonitor-api/) | Python, FastAPI, psutil, SQLite, Prometheus | API удалённого мониторинга ПК/сервера: загрузка CPU/RAM/дисков/сети, топ процессов, история снимков и метрики в формате Prometheus. |
| [`devops-stack/`](./devops-stack/) | Docker Compose, Nginx, GitHub Actions | Запуск `helpdesk-api` и `sysmonitor-api` за Nginx reverse proxy с healthchecks, volumes и примером CI workflow. |
| [`NetAdminScanner/`](./NetAdminScanner/) | C#, .NET 10, async/await | Консольная утилита сетевой диагностики: DNS-резолвинг, ICMP ping со статистикой, параллельное сканирование TCP-портов, ping-sweep подсети `/24` и отчёт в JSON. |

## Дополнительные работы

- [`python-http-server/`](./python-http-server/) — многопоточный HTTP-сервер на стандартной библиотеке Python (`http.server`).
- [`php work/`](./php%20work/) — CRM-панель тату-салона на PHP (PDO) + MySQL с авторизацией, bcrypt и CSRF-защитой.
- [`git work/`](./git%20work/) — практикум Git (ветки, конфликты слияния, revert, подмодули, Git LFS).
- [`website/`](./website/) — адаптивный многостраничный сайт (HTML5, CSS3).
- [`c# work/`](./c%23%20work/), [`er model/`](./er%20model/), [`sql database/`](./sql%20database/), [`sql database 2/`](./sql%20database%202/) — учебные работы по C# WPF и проектированию БД.
