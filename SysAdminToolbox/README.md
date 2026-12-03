# SysAdmin Toolbox (C# / WPF / .NET 10)

Десктопная утилита на **WPF (.NET 10)** с архитектурой **MVVM** для базовой диагностики рабочих станций Windows, проверки сетевой доступности, просмотра служб и ведения локального журнала заявок.

## Возможности

1. **Мониторинг ПК:**
   - Сбор загрузки CPU (`GetSystemTimes`) и RAM (`GlobalMemoryStatusEx`) с обновлением каждые 2 секунды, расчёт uptime.
   - Список логических дисков с объёмом, свободным местом и пороговыми статусами (`OK` / `Внимание` / `Критично`).
   - Список сетевых адаптеров (IPv4, MAC-адрес, статус, скорость линка).
   - Экспорт сводного отчёта состояния ПК в JSON.
2. **Диагностика сети:**
   - DNS-резолвинг и серия ICMP Ping (4 пакета, процент потерь, min/avg/max RTT).
   - Асинхронное параллельное сканирование TCP-портов (`SemaphoreSlim` + `CancellationTokenSource`) с определением популярных сервисов и возможностью отмены.
3. **Службы Windows:**
   - Загрузка и фильтрация системных служб через `ServiceController` (по имени, описанию и статусу `Running` / `Stopped`).
   - Запуск и остановка выбранной службы (при запуске с правами администратора).
4. **Журнал заявок:**
   - Локальный учёт обращений пользователей с сохранением в JSON (`%LocalAppData%\SysAdminToolbox\incidents.json`), сменой статуса и выгрузкой в CSV.

## Архитектура

- `Infrastructure/` — базовый `ObservableObject` (`INotifyPropertyChanged`), `RelayCommand` и `AsyncRelayCommand`.
- `Models/` — модели данных (`DiskItem`, `NetworkAdapterItem`, `PortScanItem`, `ServiceItem`, `IncidentRecord`, `SystemReportSnapshot`).
- `Services/` — логика сбора метрик (`SystemMetricsService`), сетевой диагностики (`NetworkDiagnosticService`), работы со службами (`WindowsServiceManager`) и хранения заявок (`IncidentStore`).
- `ViewModels/` — `MainViewModel` с привязками и командами без бизнес-логики в code-behind.

## Запуск

```bash
dotnet build
dotnet run
```
