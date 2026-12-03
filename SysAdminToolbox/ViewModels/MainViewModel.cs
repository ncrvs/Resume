using System.Collections.ObjectModel;
using System.IO;
using System.Text.Json;
using System.Windows;
using System.Windows.Threading;
using Microsoft.Win32;
using SysAdminToolbox.Infrastructure;
using SysAdminToolbox.Models;
using SysAdminToolbox.Services;

namespace SysAdminToolbox.ViewModels;

public sealed class MainViewModel : ObservableObject, IDisposable
{
    private readonly SystemMetricsService _metricsService = new();
    private readonly NetworkDiagnosticService _networkService = new();
    private readonly WindowsServiceManager _serviceManager = new();
    private readonly IncidentStore _incidentStore = new();
    private readonly DispatcherTimer _timer;

    private List<ServiceItem> _allServices = [];
    private CancellationTokenSource? _scanCts;

    // --- System Telemetry ---
    private double _cpuPercent;
    public double CpuPercent { get => _cpuPercent; set => SetProperty(ref _cpuPercent, value); }

    private double _ramPercent;
    public double RamPercent { get => _ramPercent; set => SetProperty(ref _ramPercent, value); }

    private string _ramText = "—";
    public string RamText { get => _ramText; set => SetProperty(ref _ramText, value); }

    private string _uptimeText = "—";
    public string UptimeText { get => _uptimeText; set => SetProperty(ref _uptimeText, value); }

    public string MachineSummary => $"{Environment.MachineName} · Пользователь: {Environment.UserName} · Ядер: {Environment.ProcessorCount}";
    public string OsVersion => Environment.OSVersion.VersionString;

    public ObservableCollection<DiskItem> Disks { get; } = [];
    public ObservableCollection<NetworkAdapterItem> Adapters { get; } = [];

    // --- Network Diagnostics ---
    private string _targetHost = "8.8.8.8";
    public string TargetHost { get => _targetHost; set => SetProperty(ref _targetHost, value); }

    private string _portsInput = "22,53,80,443,3306,3389,5432,8080";
    public string PortsInput { get => _portsInput; set => SetProperty(ref _portsInput, value); }

    private string _dnsResult = "Введите хост и нажмите «Запустить диагностику»";
    public string DnsResult { get => _dnsResult; set => SetProperty(ref _dnsResult, value); }

    private string _pingResult = "—";
    public string PingResult { get => _pingResult; set => SetProperty(ref _pingResult, value); }

    private bool _isScanning;
    public bool IsScanning
    {
        get => _isScanning;
        set
        {
            if (SetProperty(ref _isScanning, value))
                CancelScanCommand.RaiseCanExecuteChanged();
        }
    }

    public ObservableCollection<PortScanItem> PortResults { get; } = [];

    // --- Windows Services ---
    private string _serviceSearch = string.Empty;
    public string ServiceSearch
    {
        get => _serviceSearch;
        set { if (SetProperty(ref _serviceSearch, value)) ApplyServiceFilter(); }
    }

    private string _serviceStatusFilter = "Все";
    public string ServiceStatusFilter
    {
        get => _serviceStatusFilter;
        set { if (SetProperty(ref _serviceStatusFilter, value)) ApplyServiceFilter(); }
    }

    public string[] ServiceFilterOptions { get; } = ["Все", "Running", "Stopped"];

    private ServiceItem? _selectedService;
    public ServiceItem? SelectedService
    {
        get => _selectedService;
        set
        {
            if (SetProperty(ref _selectedService, value))
            {
                StartServiceCommand.RaiseCanExecuteChanged();
                StopServiceCommand.RaiseCanExecuteChanged();
            }
        }
    }

    public ObservableCollection<ServiceItem> FilteredServices { get; } = [];

    // --- Incident Log ---
    private string _newWorkstation = Environment.MachineName;
    public string NewWorkstation { get => _newWorkstation; set => SetProperty(ref _newWorkstation, value); }

    private string _newUserName = string.Empty;
    public string NewUserName { get => _newUserName; set => SetProperty(ref _newUserName, value); }

    private string _newCategory = "Сеть";
    public string NewCategory { get => _newCategory; set => SetProperty(ref _newCategory, value); }

    private string _newPriority = "Средний";
    public string NewPriority { get => _newPriority; set => SetProperty(ref _newPriority, value); }

    private string _newDescription = string.Empty;
    public string NewDescription { get => _newDescription; set => SetProperty(ref _newDescription, value); }

    public string[] Categories { get; } = ["Сеть", "Оборудование", "ПО / Учётки", "База данных", "Другое"];
    public string[] Priorities { get; } = ["Низкий", "Средний", "Высокий", "Критический"];

    private IncidentRecord? _selectedIncident;
    public IncidentRecord? SelectedIncident
    {
        get => _selectedIncident;
        set
        {
            if (SetProperty(ref _selectedIncident, value))
            {
                ResolveIncidentCommand.RaiseCanExecuteChanged();
                DeleteIncidentCommand.RaiseCanExecuteChanged();
            }
        }
    }

    public ObservableCollection<IncidentRecord> Incidents { get; } = [];

    // --- Status bar ---
    private string _statusMessage = "Готово";
    public string StatusMessage { get => _statusMessage; set => SetProperty(ref _statusMessage, value); }

    // --- Commands ---
    public RelayCommand RefreshSystemCommand { get; }
    public RelayCommand ExportReportCommand { get; }
    public AsyncRelayCommand RunNetworkScanCommand { get; }
    public RelayCommand CancelScanCommand { get; }
    public RelayCommand RefreshServicesCommand { get; }
    public RelayCommand StartServiceCommand { get; }
    public RelayCommand StopServiceCommand { get; }
    public RelayCommand AddIncidentCommand { get; }
    public RelayCommand ResolveIncidentCommand { get; }
    public RelayCommand DeleteIncidentCommand { get; }
    public RelayCommand ExportIncidentsCsvCommand { get; }

    public MainViewModel()
    {
        RefreshSystemCommand = new RelayCommand(_ => RefreshSystemStatic());
        ExportReportCommand = new RelayCommand(_ => ExportSystemReport());
        RunNetworkScanCommand = new AsyncRelayCommand(_ => RunNetworkDiagnosticsAsync());
        CancelScanCommand = new RelayCommand(_ => _scanCts?.Cancel(), _ => IsScanning);
        RefreshServicesCommand = new RelayCommand(_ => LoadWindowsServices());
        StartServiceCommand = new RelayCommand(_ => ToggleService(true), _ => SelectedService != null && SelectedService.Status != "Running");
        StopServiceCommand = new RelayCommand(_ => ToggleService(false), _ => SelectedService != null && SelectedService.Status == "Running");
        AddIncidentCommand = new RelayCommand(_ => AddIncident());
        ResolveIncidentCommand = new RelayCommand(_ => ResolveIncident(), _ => SelectedIncident != null);
        DeleteIncidentCommand = new RelayCommand(_ => DeleteIncident(), _ => SelectedIncident != null);
        ExportIncidentsCsvCommand = new RelayCommand(_ => ExportIncidentsCsv());

        _metricsService.SampleCpuPercent();
        RefreshLiveCounters();
        RefreshSystemStatic();
        LoadWindowsServices();
        LoadIncidents();

        _timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2) };
        _timer.Tick += (_, _) => RefreshLiveCounters();
        _timer.Start();
    }

    private void RefreshLiveCounters()
    {
        CpuPercent = _metricsService.SampleCpuPercent();
        var (totalGb, usedGb, ramPct) = _metricsService.GetMemoryInfo();
        RamPercent = ramPct;
        RamText = $"{usedGb:F1} / {totalGb:F1} ГБ ({ramPct:F0}%)";
        UptimeText = _metricsService.GetUptimeFormatted();
    }

    private void RefreshSystemStatic()
    {
        Disks.Clear();
        foreach (var d in _metricsService.GetDisks())
            Disks.Add(d);

        Adapters.Clear();
        foreach (var a in _metricsService.GetNetworkAdapters())
            Adapters.Add(a);

        StatusMessage = $"Системные данные обновлены ({DateTime.Now:HH:mm:ss})";
    }

    private void ExportSystemReport()
    {
        var dlg = new SaveFileDialog
        {
            Filter = "JSON отчёт (*.json)|*.json",
            FileName = $"sysreport_{Environment.MachineName}_{DateTime.Now:yyyyMMdd_HHmm}.json"
        };
        if (dlg.ShowDialog() != true)
            return;

        var snapshot = _metricsService.BuildSnapshot(CpuPercent);
        string json = JsonSerializer.Serialize(snapshot, new JsonSerializerOptions { WriteIndented = true });
        File.WriteAllText(dlg.FileName, json);
        StatusMessage = $"Отчёт сохранён: {dlg.FileName}";
    }

    private async Task RunNetworkDiagnosticsAsync()
    {
        string host = TargetHost.Trim();
        if (string.IsNullOrWhiteSpace(host))
        {
            MessageBox.Show("Укажите IP-адрес или доменное имя.", "Проверка ввода", MessageBoxButton.OK, MessageBoxImage.Warning);
            return;
        }

        var ports = NetworkDiagnosticService.ParsePorts(PortsInput);
        if (ports.Count == 0)
        {
            MessageBox.Show("Укажите порты (например: 80,443,3389 или 20-80).", "Проверка ввода", MessageBoxButton.OK, MessageBoxImage.Warning);
            return;
        }

        _scanCts?.Dispose();
        _scanCts = new CancellationTokenSource();
        IsScanning = true;
        PortResults.Clear();
        DnsResult = "Выполняется DNS-запрос и ICMP Ping...";
        PingResult = "—";
        StatusMessage = $"Диагностика {host}...";

        try
        {
            var (dns, ping) = await _networkService.PingAndResolveAsync(host, _scanCts.Token);
            DnsResult = dns;
            PingResult = ping;

            StatusMessage = $"Сканирование {ports.Count} TCP-портов на {host}...";
            var results = await _networkService.ScanPortsAsync(host, ports, 1000, _scanCts.Token);
            foreach (var r in results)
                PortResults.Add(r);

            int openCount = results.Count(r => r.State == "Открыт");
            StatusMessage = $"Диагностика {host} завершена: открыто портов {openCount} из {results.Count}";
        }
        catch (OperationCanceledException)
        {
            StatusMessage = "Сканирование отменено пользователем";
        }
        catch (Exception ex)
        {
            StatusMessage = $"Ошибка диагностики: {ex.Message}";
        }
        finally
        {
            IsScanning = false;
        }
    }

    private void LoadWindowsServices()
    {
        try
        {
            _allServices = _serviceManager.GetServices();
            ApplyServiceFilter();
            StatusMessage = $"Загружено служб Windows: {_allServices.Count}";
        }
        catch (Exception ex)
        {
            StatusMessage = $"Не удалось получить службы: {ex.Message}";
        }
    }

    private void ApplyServiceFilter()
    {
        string q = ServiceSearch.Trim();
        IEnumerable<ServiceItem> query = _allServices;

        if (ServiceStatusFilter != "Все")
            query = query.Where(s => string.Equals(s.Status, ServiceStatusFilter, StringComparison.OrdinalIgnoreCase));

        if (!string.IsNullOrEmpty(q))
            query = query.Where(s =>
                s.ServiceName.Contains(q, StringComparison.OrdinalIgnoreCase) ||
                s.DisplayName.Contains(q, StringComparison.OrdinalIgnoreCase));

        FilteredServices.Clear();
        foreach (var item in query)
            FilteredServices.Add(item);
    }

    private void ToggleService(bool start)
    {
        if (SelectedService == null)
            return;

        try
        {
            _serviceManager.ChangeState(SelectedService.ServiceName, start);
            StatusMessage = start
                ? $"Служба «{SelectedService.ServiceName}» запущена"
                : $"Служба «{SelectedService.ServiceName}» остановлена";
            LoadWindowsServices();
        }
        catch (Exception ex)
        {
            MessageBox.Show(
                $"Не удалось изменить состояние службы «{SelectedService.DisplayName}».\n\nПричина: {ex.Message}\n\nДля управления системными службами запустите приложение от имени администратора.",
                "Управление службами",
                MessageBoxButton.OK,
                MessageBoxImage.Warning);
        }
    }

    private void LoadIncidents()
    {
        Incidents.Clear();
        foreach (var item in _incidentStore.Load())
            Incidents.Add(item);
    }

    private void AddIncident()
    {
        if (string.IsNullOrWhiteSpace(NewUserName) || string.IsNullOrWhiteSpace(NewDescription))
        {
            MessageBox.Show("Заполните имя пользователя и описание проблемы.", "Новая заявка", MessageBoxButton.OK, MessageBoxImage.Warning);
            return;
        }

        int nextId = Incidents.Count > 0 ? Incidents.Max(i => i.Id) + 1 : 1;
        var record = new IncidentRecord
        {
            Id = nextId,
            CreatedAt = DateTime.Now,
            Workstation = string.IsNullOrWhiteSpace(NewWorkstation) ? Environment.MachineName : NewWorkstation.Trim(),
            UserName = NewUserName.Trim(),
            Category = NewCategory,
            Priority = NewPriority,
            Status = "Открыта",
            Description = NewDescription.Trim()
        };

        Incidents.Insert(0, record);
        _incidentStore.Save(Incidents);
        NewUserName = string.Empty;
        NewDescription = string.Empty;
        StatusMessage = $"Заявка #{record.Id} добавлена";
    }

    private void ResolveIncident()
    {
        if (SelectedIncident == null)
            return;

        SelectedIncident.Status = "Решена";
        _incidentStore.Save(Incidents);
        var list = Incidents.ToList();
        Incidents.Clear();
        foreach (var item in list)
            Incidents.Add(item);
        StatusMessage = "Статус заявки обновлён на «Решена»";
    }

    private void DeleteIncident()
    {
        if (SelectedIncident == null)
            return;

        int id = SelectedIncident.Id;
        Incidents.Remove(SelectedIncident);
        _incidentStore.Save(Incidents);
        StatusMessage = $"Заявка #{id} удалена";
    }

    private void ExportIncidentsCsv()
    {
        var dlg = new SaveFileDialog
        {
            Filter = "CSV файл (*.csv)|*.csv",
            FileName = $"incidents_{DateTime.Now:yyyyMMdd}.csv"
        };
        if (dlg.ShowDialog() != true)
            return;

        IncidentStore.ExportCsv(Incidents, dlg.FileName);
        StatusMessage = $"Журнал экспортирован: {dlg.FileName}";
    }

    public void Dispose()
    {
        _timer.Stop();
        _scanCts?.Cancel();
        _scanCts?.Dispose();
    }
}
