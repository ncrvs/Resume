using System.Collections.Concurrent;
using System.Diagnostics;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;

namespace NetAdminScanner;

/// <summary>
/// Сервис сетевой диагностики: DNS, ICMP Ping, параллельное сканирование TCP-портов и Ping-sweep подсети.
/// </summary>
public static class ScannerService
{
    /// <summary>
    /// Словарь стандартных TCP-портов и соответствующих им сетевых служб.
    /// </summary>
    private static readonly IReadOnlyDictionary<int, string> KnownServices = new Dictionary<int, string>
    {
        [21] = "FTP",
        [22] = "SSH",
        [25] = "SMTP",
        [53] = "DNS",
        [80] = "HTTP",
        [110] = "POP3",
        [143] = "IMAP",
        [443] = "HTTPS",
        [445] = "SMB",
        [1433] = "MSSQL",
        [3306] = "MySQL",
        [3389] = "RDP",
        [5432] = "PostgreSQL",
        [6379] = "Redis",
        [8080] = "HTTP-Alt",
    };

    public static readonly int[] DefaultPorts =
    [
        21, 22, 25, 53, 80, 110, 143, 443, 445, 1433, 3306, 3389, 5432, 6379, 8080
    ];

    public static string GetServiceName(int port) =>
        KnownServices.TryGetValue(port, out var name) ? name : "Unknown";

    /// <summary>
    /// Парсит строку портов вида "22,80,443,3389", "1-1024" или комбинированный вариант "22,80,8000-8010".
    /// </summary>
    public static List<int> ParsePorts(string? rawPorts)
    {
        if (string.IsNullOrWhiteSpace(rawPorts))
        {
            return [.. DefaultPorts];
        }

        var ports = new SortedSet<int>();
        var segments = rawPorts.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);

        foreach (var segment in segments)
        {
            if (segment.Contains('-'))
            {
                var bounds = segment.Split('-', StringSplitOptions.TrimEntries);
                if (bounds.Length != 2 ||
                    !int.TryParse(bounds[0], out int start) ||
                    !int.TryParse(bounds[1], out int end) ||
                    start < 1 || end > 65535 || start > end)
                {
                    throw new ArgumentException($"Некорректный диапазон портов: '{segment}'. Ожидается формат 1-1024.");
                }

                for (int p = start; p <= end; p++)
                {
                    ports.Add(p);
                }
            }
            else
            {
                if (!int.TryParse(segment, out int port) || port < 1 || port > 65535)
                {
                    throw new ArgumentException($"Некорректный номер порта: '{segment}'. Допустимо 1..65535.");
                }
                ports.Add(port);
            }
        }

        if (ports.Count == 0)
        {
            throw new ArgumentException("Список портов пуст.");
        }

        return [.. ports];
    }

    /// <summary>
    /// Выполняет DNS-резолвинг хоста с разделением адресов на IPv4 и IPv6.
    /// </summary>
    public static async Task<DnsResolutionResult> ResolveDnsAsync(string host)
    {
        var result = new DnsResolutionResult { Query = host };
        try
        {
            IPHostEntry entry = await Dns.GetHostEntryAsync(host);
            result.Success = true;
            result.HostName = entry.HostName;

            foreach (var addr in entry.AddressList)
            {
                if (addr.AddressFamily == AddressFamily.InterNetwork)
                {
                    result.IPv4Addresses.Add(addr.ToString());
                }
                else if (addr.AddressFamily == AddressFamily.InterNetworkV6)
                {
                    result.IPv6Addresses.Add(addr.ToString());
                }
            }
        }
        catch (Exception ex)
        {
            result.Success = false;
            result.Error = ex.Message;
        }

        return result;
    }

    /// <summary>
    /// Выполняет серию ICMP Ping-запросов (по умолчанию 4) и рассчитывает min/avg/max RTT и % потерь.
    /// </summary>
    public static async Task<PingSummaryResult> PingSeriesAsync(string host, int count = 4, int timeoutMs = 1500)
    {
        var summary = new PingSummaryResult { Sent = count };
        var rtts = new List<long>();

        using var ping = new Ping();
        for (int i = 1; i <= count; i++)
        {
            var attempt = new PingAttemptResult { Sequence = i };
            try
            {
                PingReply reply = await ping.SendPingAsync(host, timeoutMs);
                attempt.Status = reply.Status.ToString();
                attempt.ReplyAddress = reply.Address?.ToString();

                if (reply.Status == IPStatus.Success)
                {
                    attempt.Success = true;
                    attempt.RoundtripTimeMs = reply.RoundtripTime;
                    rtts.Add(reply.RoundtripTime);
                }
            }
            catch (Exception ex)
            {
                attempt.Success = false;
                attempt.Status = ex.InnerException?.Message ?? ex.Message;
            }

            summary.Attempts.Add(attempt);

            // Небольшая пауза между пакетами, кроме последнего
            if (i < count)
            {
                await Task.Delay(200);
            }
        }

        summary.Received = rtts.Count;
        summary.PacketLossPercent = Math.Round((double)(count - rtts.Count) / count * 100.0, 1);

        if (rtts.Count > 0)
        {
            summary.MinRttMs = rtts.Min();
            summary.MaxRttMs = rtts.Max();
            summary.AvgRttMs = Math.Round(rtts.Average(), 1);
        }

        return summary;
    }

    /// <summary>
    /// Параллельное сканирование TCP-портов с ограничением конкурентности (SemaphoreSlim)
    /// и корректной отменой по CancellationTokenSource без утечки необработанных задач.
    /// </summary>
    public static async Task<List<PortScanResult>> ScanPortsAsync(
        string host,
        IReadOnlyCollection<int> ports,
        int timeoutMs = 1000,
        int maxConcurrency = 50)
    {
        using var semaphore = new SemaphoreSlim(maxConcurrency);
        var results = new ConcurrentBag<PortScanResult>();

        var tasks = ports.Select(async port =>
        {
            await semaphore.WaitAsync();
            try
            {
                var result = await CheckSinglePortAsync(host, port, timeoutMs);
                results.Add(result);
            }
            finally
            {
                semaphore.Release();
            }
        });

        await Task.WhenAll(tasks);
        return results.OrderBy(r => r.Port).ToList();
    }

    private static async Task<PortScanResult> CheckSinglePortAsync(string host, int port, int timeoutMs)
    {
        var result = new PortScanResult
        {
            Port = port,
            Service = GetServiceName(port),
        };

        using var client = new TcpClient();
        using var cts = new CancellationTokenSource(timeoutMs);
        var sw = Stopwatch.StartNew();

        try
        {
            await client.ConnectAsync(host, port, cts.Token);
            sw.Stop();
            result.Status = "Open";
            result.LatencyMs = sw.ElapsedMilliseconds;
        }
        catch (OperationCanceledException)
        {
            result.Status = "Filtered";
            result.Detail = $"Тайм-аут ({timeoutMs} мс)";
        }
        catch (SocketException ex)
        {
            result.Status = "Closed";
            result.Detail = ex.SocketErrorCode.ToString();
        }
        catch (Exception ex)
        {
            result.Status = "Closed";
            result.Detail = ex.Message;
        }

        return result;
    }

    /// <summary>
    /// Выполняет параллельный Ping-sweep подсети /24 (.1..254) с ограничением SemaphoreSlim(50).
    /// </summary>
    public static async Task<SubnetSweepReport> SweepSubnetAsync(
        string subnetPrefix,
        int timeoutMs = 800,
        int maxConcurrency = 50)
    {
        string normalized = NormalizeSubnetPrefix(subnetPrefix);
        var report = new SubnetSweepReport
        {
            SubnetPrefix = normalized,
            ScannedHosts = 254,
        };

        using var semaphore = new SemaphoreSlim(maxConcurrency);
        var alive = new ConcurrentBag<SubnetHostResult>();

        var tasks = Enumerable.Range(1, 254).Select(async octet =>
        {
            string ip = $"{normalized}.{octet}";
            await semaphore.WaitAsync();
            try
            {
                using var ping = new Ping();
                PingReply reply = await ping.SendPingAsync(ip, timeoutMs);
                if (reply.Status == IPStatus.Success)
                {
                    string? hostName = null;
                    try
                    {
                        var entry = await Dns.GetHostEntryAsync(ip);
                        hostName = entry.HostName;
                    }
                    catch
                    {
                        // Обратный DNS (PTR) может отсутствовать — это нормально для локальных сетей
                    }

                    alive.Add(new SubnetHostResult
                    {
                        IpAddress = ip,
                        RoundtripTimeMs = reply.RoundtripTime,
                        HostName = hostName,
                    });
                }
            }
            catch
            {
                // Недоступный хост пропускаем
            }
            finally
            {
                semaphore.Release();
            }
        });

        await Task.WhenAll(tasks);

        // Сортируем найденные хосты по последнему октету IP-адреса
        report.AliveHosts = alive
            .OrderBy(h => int.Parse(h.IpAddress.Split('.').Last()))
            .ToList();

        return report;
    }

    /// <summary>
    /// Проверяет и нормализует префикс подсети формата "192.168.1" (или "192.168.1.0/24").
    /// </summary>
    public static string NormalizeSubnetPrefix(string input)
    {
        if (string.IsNullOrWhiteSpace(input))
        {
            throw new ArgumentException("Префикс подсети не указан.");
        }

        string cleaned = input.Trim();
        int slashIdx = cleaned.IndexOf('/');
        if (slashIdx >= 0)
        {
            cleaned = cleaned[..slashIdx];
        }

        var parts = cleaned.Split('.', StringSplitOptions.RemoveEmptyEntries);
        if (parts.Length == 4)
        {
            parts = parts[..3];
        }

        if (parts.Length != 3 || !parts.All(p => byte.TryParse(p, out _)))
        {
            throw new ArgumentException($"Некорректная подсеть: '{input}'. Пример: 192.168.1");
        }

        return string.Join('.', parts);
    }
}
