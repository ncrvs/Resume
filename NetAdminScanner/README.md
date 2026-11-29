# NetAdminScanner

Консольная утилита сетевой диагностики для системных администраторов на **C# (.NET 10)**.

## Возможности

- **Два режима работы**: CLI-аргументы для автоматизации и интерактивное меню при запуске без параметров.
- **DNS-резолвинг** (`Dns.GetHostEntryAsync`) с выводом канонического имени хоста, IPv4 и IPv6 адресов.
- **Серия из 4 ICMP Ping-запросов** с расчётом `min / avg / max RTT` и процента потерь пакетов.
- **Параллельное сканирование TCP-портов** с ограничением конкурентности через `SemaphoreSlim` и безопасным тайм-аутом через `CancellationTokenSource` (без утечек необработанных исключений).
- **Определение стандартных сервисов** по номеру порта (`21 FTP`, `22 SSH`, `25 SMTP`, `53 DNS`, `80 HTTP`, `110 POP3`, `143 IMAP`, `443 HTTPS`, `445 SMB`, `1433 MSSQL`, `3306 MySQL`, `3389 RDP`, `5432 PostgreSQL`, `6379 Redis`, `8080 HTTP-Alt`).
- **Ping-sweep подсети /24** (`1..254`) в 50 потоков (`SemaphoreSlim(50)`) с попыткой обратного DNS-резолвинга.
- **Экспорт отчётов в JSON** (`System.Text.Json`) для дальнейшего анализа или сохранения в тикеты.

## Структура проекта

```text
NetAdminScanner/
├── NetAdminScanner.slnx
├── README.md
└── NetAdminScanner/
    ├── NetAdminScanner.csproj
    ├── Models.cs           # Модели данных и JSON-отчётов
    ├── ScannerService.cs   # Логика DNS, ICMP Ping, TCP-сканера и Ping-sweep
    └── Program.cs          # CLI-парсер, интерактивное меню и цветной вывод
```

## Сборка и запуск

Требуется установленный **.NET 10 SDK**.

```bash
cd NetAdminScanner
dotnet build
```

### Примеры запуска

```bash
# Интерактивное меню
dotnet run --project NetAdminScanner

# Справка по параметрам
dotnet run --project NetAdminScanner -- --help

# Диагностика узла с проверкой конкретных портов и сохранением отчёта в JSON
dotnet run --project NetAdminScanner -- --host 8.8.8.8 --ports 53,80,443,3389 --timeout 1000 --json report.json

# Сканирование диапазона портов
dotnet run --project NetAdminScanner -- --host 127.0.0.1 --ports 1-1024 --timeout 500

# Поиск активных устройств в локальной подсети /24
dotnet run --project NetAdminScanner -- --subnet 192.168.1 --timeout 600 --json lan_report.json
```
