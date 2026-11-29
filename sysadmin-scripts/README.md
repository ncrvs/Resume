# SysAdmin Scripts (PowerShell и Bash)

Набор скриптов и конфигов для администрирования Windows и Linux: массовое создание пользователей из CSV, резервное копирование с ротацией и проверкой SHA-256, сбор отчёта о состоянии ОС, диагностика сети, анализ логов Nginx/SSH, unit-файл systemd и конфиг Nginx.

## Структура репозитория

```text
sysadmin-scripts/
├── windows/
│   ├── users_sample.csv              # Шаблон CSV для массового создания учётных записей
│   ├── Bulk-CreateUsers.ps1          # Создание пользователей в AD или Local + DryRun + CSV-отчёт
│   ├── Backup-WithRotation.ps1       # ZIP-бэкап папок + SHA-256 + ротация по RetentionDays
│   ├── Get-SystemHealthReport.ps1    # Сбор CPU/RAM/Disk/Services/EventLog -> HTML-отчёт
│   └── Test-NetworkTroubleshoot.ps1  # Автоматическая диагностика адаптеров, DHCP, шлюза, DNS, TCP
└── linux/
    ├── backup_rotate.sh              # tar.gz + sha256sum + find -mtime ротация (set -euo pipefail)
    ├── server_healthcheck.sh         # Проверка CPU, RAM, дисков, systemd-служб и портов (ss)
    ├── log_analyzer.sh               # Анализ Nginx access.log и SSH auth.log (brute-force)
    └── configs/
        ├── sysmonitor.service        # systemd unit с hardening (ProtectSystem, Restart=on-failure)
        ├── nginx-reverse-proxy.conf  # Nginx reverse proxy с rate-limiting и security headers
        └── crontab.example           # Примеры расписания cron для бэкапов и аудита
```

## Примеры запуска

### Windows (PowerShell 5.1 / 7+)

```powershell
# 1. Безопасный предпросмотр массового создания пользователей (без реальных изменений)
.\windows\Bulk-CreateUsers.ps1 -CsvPath .\windows\users_sample.csv -Mode AD -DryRun

# 2. Резервное копирование с хранением архивов 14 дней
.\windows\Backup-WithRotation.ps1 -SourcePaths "C:\Projects","C:\Configs" -DestinationDir "D:\Backups" -RetentionDays 14

# 3. Генерация HTML-отчёта о состоянии сервера (ошибки Event Log за 24 часа)
.\windows\Get-SystemHealthReport.ps1 -OutputPath .\health_report.html

# 4. Комплексная сетевая диагностика
.\windows\Test-NetworkTroubleshoot.ps1 -DnsTestHost "ya.ru" -TcpTargets @("8.8.8.8:53","ya.ru:443")
```

### Linux (Bash)

```bash
chmod +x linux/*.sh

# 1. Бэкап каталогов с ротацией (хранение 7 дней)
BACKUP_DIR=/var/backups/sysadmin RETENTION_DAYS=7 ./linux/backup_rotate.sh /etc /var/www

# 2. Проверка состояния сервера и systemd-сервисов
SERVICES="ssh nginx docker" DISK_WARN_PCT=80 ./linux/server_healthcheck.sh

# 3. Анализ логов Nginx и поиск SSH brute-force атак
./linux/log_analyzer.sh --nginx /var/log/nginx/access.log --auth /var/log/auth.log --top 10
```

## Развёртывание конфигураций Linux

- **`sysmonitor.service`**: скопировать в `/etc/systemd/system/sysmonitor.service`, затем выполнить `systemctl daemon-reload && systemctl enable --now sysmonitor`.
- **`nginx-reverse-proxy.conf`**: скопировать в `/etc/nginx/sites-available/`, создать симлинк в `sites-enabled/`, проверить конфиг `nginx -t` и перезагрузить `systemctl reload nginx`.
- **`crontab.example`**: использовать как шаблон для `crontab -e`.
