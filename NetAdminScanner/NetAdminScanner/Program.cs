using System.Text.Encodings.Web;
using System.Text.Json;

namespace NetAdminScanner;

internal sealed class CliOptions
{
    public string? Host { get; set; }
    public string? Subnet { get; set; }
    public string? PortsRaw { get; set; }
    public int TimeoutMs { get; set; } = 1000;
    public string? JsonOutputPath { get; set; }
    public bool ShowHelp { get; set; }
}

internal class Program
{
    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        WriteIndented = true,
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
    };

    private static async Task<int> Main(string[] args)
    {
        Console.OutputEncoding = System.Text.Encoding.UTF8;

        try
        {
            // При запуске без аргументов открываем интерактивное меню
            if (args.Length == 0)
            {
                await RunInteractiveMenuAsync();
                return 0;
            }

            CliOptions options = ParseArgs(args);

            if (options.ShowHelp)
            {
                PrintHelp();
                return 0;
            }

            if (!string.IsNullOrWhiteSpace(options.Host) && !string.IsNullOrWhiteSpace(options.Subnet))
            {
                WriteError("Укажите либо --host, либо --subnet (не оба одновременно).");
                return 1;
            }

            if (!string.IsNullOrWhiteSpace(options.Host))
            {
                await RunHostDiagnosticAsync(options.Host, options.PortsRaw, options.TimeoutMs, options.JsonOutputPath);
                return 0;
            }

            if (!string.IsNullOrWhiteSpace(options.Subnet))
            {
                await RunSubnetSweepAsync(options.Subnet, options.TimeoutMs, options.JsonOutputPath);
                return 0;
            }

            WriteError("Не указан режим работы. Используйте --host или --subnet (подробнее: --help).");
            return 1;
        }
        catch (ArgumentException ex)
        {
            WriteError($"Ошибка аргументов: {ex.Message}");
            return 1;
        }
        catch (Exception ex)
        {
            WriteError($"Непредвиденная ошибка: {ex.Message}");
            return 1;
        }
    }

    private static async Task RunInteractiveMenuAsync()
    {
        while (true)
        {
            Console.WriteLine("\n=============================================");
            Console.WriteLine("   NetAdminScanner — Сетевая диагностика");
            Console.WriteLine("=============================================");
            Console.WriteLine("1. Диагностика хоста (DNS + 4x Ping + TCP порты)");
            Console.WriteLine("2. Ping-sweep подсети /24 (поиск активных хостов)");
            Console.WriteLine("0. Выход");
            Console.Write("\nВыберите режим [0-2]: ");

            string? choice = Console.ReadLine()?.Trim();
            if (choice == "0" || choice is null)
            {
                Console.WriteLine("Выход из программы.");
                break;
            }

            if (choice == "1")
            {
                Console.Write("Введите IP-адрес или домен (например, 8.8.8.8 или google.com): ");
                string? host = Console.ReadLine()?.Trim();
                if (string.IsNullOrWhiteSpace(host))
                {
                    WriteError("Хост не может быть пустым.");
                    continue;
                }

                Console.Write("Порты (например, 22,80,443,3389 или 1-1024; Enter = стандартные): ");
                string? portsRaw = Console.ReadLine()?.Trim();

                Console.Write("Тайм-аут подключения в мс [Enter = 1000]: ");
                string? timeoutInput = Console.ReadLine()?.Trim();
                int timeoutMs = int.TryParse(timeoutInput, out int parsedTimeout) && parsedTimeout > 0
                    ? parsedTimeout
                    : 1000;

                Console.Write("Путь для сохранения JSON-отчёта (Enter = не сохранять): ");
                string? jsonPath = Console.ReadLine()?.Trim();

                await RunHostDiagnosticAsync(
                    host,
                    string.IsNullOrWhiteSpace(portsRaw) ? null : portsRaw,
                    timeoutMs,
                    string.IsNullOrWhiteSpace(jsonPath) ? null : jsonPath);
            }
            else if (choice == "2")
            {
                Console.Write("Введите префикс подсети /24 (например, 192.168.1): ");
                string? subnet = Console.ReadLine()?.Trim();
                if (string.IsNullOrWhiteSpace(subnet))
                {
                    WriteError("Префикс подсети не может быть пустым.");
                    continue;
                }

                Console.Write("Тайм-аут ping в мс [Enter = 800]: ");
                string? timeoutInput = Console.ReadLine()?.Trim();
                int timeoutMs = int.TryParse(timeoutInput, out int parsedTimeout) && parsedTimeout > 0
                    ? parsedTimeout
                    : 800;

                Console.Write("Путь для сохранения JSON-отчёта (Enter = не сохранять): ");
                string? jsonPath = Console.ReadLine()?.Trim();

                await RunSubnetSweepAsync(
                    subnet,
                    timeoutMs,
                    string.IsNullOrWhiteSpace(jsonPath) ? null : jsonPath);
            }
            else
            {
                WriteError("Неизвестный пункт меню. Введите 0, 1 или 2.");
            }
        }
    }

    private static async Task RunHostDiagnosticAsync(string host, string? portsRaw, int timeoutMs, string? jsonPath)
    {
        List<int> ports = ScannerService.ParsePorts(portsRaw);

        Console.WriteLine($"\n--- Диагностика хоста: {host} ---");

        // 1. DNS-резолвинг
        Console.WriteLine("\n[1/3] DNS-резолвинг...");
        DnsResolutionResult dns = await ScannerService.ResolveDnsAsync(host);
        if (dns.Success)
        {
            WriteSuccess($"  Имя хоста: {dns.HostName}");
            Console.WriteLine($"  IPv4: {(dns.IPv4Addresses.Count > 0 ? string.Join(", ", dns.IPv4Addresses) : "нет")}");
            Console.WriteLine($"  IPv6: {(dns.IPv6Addresses.Count > 0 ? string.Join(", ", dns.IPv6Addresses) : "нет")}");
        }
        else
        {
            WriteWarning($"  DNS-резолвинг не удался: {dns.Error}");
        }

        // 2. Серия из 4 ICMP Ping-запросов
        Console.WriteLine("\n[2/3] Отправка серии из 4 ICMP Ping-запросов...");
        PingSummaryResult pingSummary = await ScannerService.PingSeriesAsync(host, count: 4, timeoutMs: Math.Max(timeoutMs, 1000));
        foreach (var attempt in pingSummary.Attempts)
        {
            if (attempt.Success)
            {
                WriteSuccess($"  Ответ #{attempt.Sequence} от {attempt.ReplyAddress}: время={attempt.RoundtripTimeMs} мс");
            }
            else
            {
                WriteError($"  Запрос #{attempt.Sequence}: {attempt.Status}");
            }
        }

        Console.WriteLine($"  Итого: отправлено={pingSummary.Sent}, получено={pingSummary.Received}, потери={pingSummary.PacketLossPercent}%");
        if (pingSummary.Received > 0)
        {
            Console.WriteLine($"  RTT (мс): min={pingSummary.MinRttMs}, avg={pingSummary.AvgRttMs}, max={pingSummary.MaxRttMs}");
        }

        // 3. Параллельное сканирование TCP-портов
        Console.WriteLine($"\n[3/3] Параллельное сканирование TCP-портов ({ports.Count} шт., timeout={timeoutMs} мс)...");
        List<PortScanResult> portResults = await ScannerService.ScanPortsAsync(host, ports, timeoutMs);

        bool compactOutput = ports.Count > 30;
        var openPorts = portResults.Where(p => p.Status == "Open").ToList();

        if (compactOutput)
        {
            Console.WriteLine($"  Открытых портов: {openPorts.Count} из {portResults.Count}");
            foreach (var p in openPorts)
            {
                WriteSuccess($"  [OPEN]     {p.Port,5}/tcp  ({p.Service})  — {p.LatencyMs} мс");
            }
        }
        else
        {
            foreach (var p in portResults)
            {
                if (p.Status == "Open")
                {
                    WriteSuccess($"  [OPEN]     {p.Port,5}/tcp  ({p.Service,-10})  — {p.LatencyMs} мс");
                }
                else if (p.Status == "Filtered")
                {
                    WriteWarning($"  [FILTERED] {p.Port,5}/tcp  ({p.Service,-10})  — {p.Detail}");
                }
                else
                {
                    Console.ForegroundColor = ConsoleColor.DarkGray;
                    Console.WriteLine($"  [CLOSED]   {p.Port,5}/tcp  ({p.Service,-10})  — {p.Detail}");
                    Console.ResetColor();
                }
            }
        }

        var report = new HostDiagnosticReport
        {
            TargetHost = host,
            TimeoutMs = timeoutMs,
            Dns = dns,
            Ping = pingSummary,
            Ports = portResults,
        };

        if (!string.IsNullOrWhiteSpace(jsonPath))
        {
            await SaveJsonReportAsync(jsonPath, report);
        }
    }

    private static async Task RunSubnetSweepAsync(string subnet, int timeoutMs, string? jsonPath)
    {
        string normalized = ScannerService.NormalizeSubnetPrefix(subnet);
        Console.WriteLine($"\n--- Ping-sweep подсети {normalized}.1-254 (timeout={timeoutMs} мс, потоков=50) ---");

        SubnetSweepReport report = await ScannerService.SweepSubnetAsync(normalized, timeoutMs);

        Console.WriteLine($"Найдено активных узлов: {report.AliveCount} из {report.ScannedHosts}");
        foreach (var node in report.AliveHosts)
        {
            string hostSuffix = string.IsNullOrWhiteSpace(node.HostName) ? "" : $" ({node.HostName})";
            WriteSuccess($"  [UP] {node.IpAddress,-15}  RTT={node.RoundtripTimeMs,4} мс{hostSuffix}");
        }

        if (!string.IsNullOrWhiteSpace(jsonPath))
        {
            await SaveJsonReportAsync(jsonPath, report);
        }
    }

    private static async Task SaveJsonReportAsync<T>(string path, T report)
    {
        string fullPath = Path.GetFullPath(path);
        string? dir = Path.GetDirectoryName(fullPath);
        if (!string.IsNullOrEmpty(dir))
        {
            Directory.CreateDirectory(dir);
        }

        string json = JsonSerializer.Serialize(report, JsonOptions);
        await File.WriteAllTextAsync(fullPath, json);
        WriteSuccess($"\nОтчёт сохранён в JSON: {fullPath}");
    }

    private static CliOptions ParseArgs(string[] args)
    {
        var opts = new CliOptions();

        for (int i = 0; i < args.Length; i++)
        {
            string arg = args[i];
            switch (arg)
            {
                case "-h":
                case "--help":
                    opts.ShowHelp = true;
                    break;
                case "--host":
                    opts.Host = RequireValue(args, ref i, "--host");
                    break;
                case "--subnet":
                    opts.Subnet = RequireValue(args, ref i, "--subnet");
                    break;
                case "--ports":
                    opts.PortsRaw = RequireValue(args, ref i, "--ports");
                    break;
                case "--timeout":
                    string rawTimeout = RequireValue(args, ref i, "--timeout");
                    if (!int.TryParse(rawTimeout, out int timeout) || timeout < 50 || timeout > 30000)
                    {
                        throw new ArgumentException("Параметр --timeout должен быть числом от 50 до 30000 мс.");
                    }
                    opts.TimeoutMs = timeout;
                    break;
                case "--json":
                    opts.JsonOutputPath = RequireValue(args, ref i, "--json");
                    break;
                default:
                    throw new ArgumentException($"Неизвестный аргумент: '{arg}'. Используйте --help.");
            }
        }

        return opts;
    }

    private static string RequireValue(string[] args, ref int index, string flagName)
    {
        if (index + 1 >= args.Length)
        {
            throw new ArgumentException($"Для аргумента {flagName} не передано значение.");
        }
        return args[++index];
    }

    private static void PrintHelp()
    {
        Console.WriteLine(
            """
            NetAdminScanner — консольная утилита сетевой диагностики (.NET 10)

            Использование:
              NetAdminScanner                                           Запуск интерактивного меню
              NetAdminScanner --host <ip|domain> [опции]                Диагностика узла (DNS + 4x Ping + TCP порты)
              NetAdminScanner --subnet <A.B.C> [опции]                  Параллельный Ping-sweep подсети .1..254

            Опции:
              --host <target>      Целевой IP-адрес или доменное имя
              --subnet <prefix>    Префикс подсети /24 (например, 192.168.1)
              --ports <spec>       Список или диапазон портов (например, 22,80,443,3389 или 1-1024)
              --timeout <ms>       Тайм-аут в миллисекундах (по умолчанию 1000)
              --json <file>        Сохранить структурированный отчёт в JSON
              -h, --help           Показать эту справку

            Примеры:
              NetAdminScanner --host 8.8.8.8 --ports 53,80,443 --timeout 1000 --json report.json
              NetAdminScanner --host localhost --ports 1-1024
              NetAdminScanner --subnet 192.168.1 --timeout 500 --json lan.json
            """);
    }

    private static void WriteSuccess(string text)
    {
        Console.ForegroundColor = ConsoleColor.Green;
        Console.WriteLine(text);
        Console.ResetColor();
    }

    private static void WriteWarning(string text)
    {
        Console.ForegroundColor = ConsoleColor.Yellow;
        Console.WriteLine(text);
        Console.ResetColor();
    }

    private static void WriteError(string text)
    {
        Console.ForegroundColor = ConsoleColor.Red;
        Console.WriteLine(text);
        Console.ResetColor();
    }
}
