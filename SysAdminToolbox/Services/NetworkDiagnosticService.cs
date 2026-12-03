using System.Diagnostics;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using SysAdminToolbox.Models;

namespace SysAdminToolbox.Services;

public sealed class NetworkDiagnosticService
{
    private static readonly Dictionary<int, string> KnownPorts = new()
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
        [1433] = "MS SQL",
        [3306] = "MySQL",
        [3389] = "RDP",
        [5432] = "PostgreSQL",
        [6379] = "Redis",
        [8080] = "HTTP-Alt"
    };

    public async Task<(string ResolvedInfo, string PingSummary)> PingAndResolveAsync(string host, CancellationToken ct)
    {
        string resolved;
        try
        {
            var entry = await Dns.GetHostEntryAsync(host, ct);
            var ips = entry.AddressList
                .Where(ip => ip.AddressFamily == AddressFamily.InterNetwork)
                .Select(ip => ip.ToString())
                .Distinct()
                .ToList();
            resolved = ips.Count > 0 ? $"{entry.HostName} ({string.Join(", ", ips)})" : entry.HostName;
        }
        catch (Exception ex)
        {
            resolved = $"DNS ошибка: {ex.Message}";
        }

        var rtts = new List<long>();
        int sent = 4;
        for (int i = 0; i < sent; i++)
        {
            ct.ThrowIfCancellationRequested();
            try
            {
                using var ping = new Ping();
                var reply = await ping.SendPingAsync(host, 1500);
                if (reply.Status == IPStatus.Success)
                    rtts.Add(reply.RoundtripTime);
            }
            catch
            {
                // пакет потерян
            }
        }

        string pingSummary = rtts.Count > 0
            ? $"Доступен: {rtts.Count}/{sent} пакетов (потери {(sent - rtts.Count) * 100 / sent}%), min={rtts.Min()} мс, avg={Math.Round(rtts.Average(), 1)} мс, max={rtts.Max()} мс"
            : $"Не отвечает на ICMP Ping (0/{sent} пакетов, возможно ICMP заблокирован фаерволом)";

        return (resolved, pingSummary);
    }

    public static List<int> ParsePorts(string input)
    {
        var ports = new SortedSet<int>();
        foreach (var raw in input.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
        {
            if (raw.Contains('-'))
            {
                var bounds = raw.Split('-', 2);
                if (int.TryParse(bounds[0], out int start) && int.TryParse(bounds[1], out int end))
                {
                    start = Math.Clamp(start, 1, 65535);
                    end = Math.Clamp(end, start, Math.Min(65535, start + 1024));
                    for (int p = start; p <= end; p++)
                        ports.Add(p);
                }
            }
            else if (int.TryParse(raw, out int single) && single is >= 1 and <= 65535)
            {
                ports.Add(single);
            }
        }
        return ports.ToList();
    }

    public async Task<List<PortScanItem>> ScanPortsAsync(string host, IReadOnlyList<int> ports, int timeoutMs, CancellationToken ct)
    {
        using var semaphore = new SemaphoreSlim(32);
        var tasks = ports.Select(async port =>
        {
            await semaphore.WaitAsync(ct);
            try
            {
                return await CheckSinglePortAsync(host, port, timeoutMs, ct);
            }
            finally
            {
                semaphore.Release();
            }
        });

        var results = await Task.WhenAll(tasks);
        return results.OrderBy(r => r.Port).ToList();
    }

    private static async Task<PortScanItem> CheckSinglePortAsync(string host, int port, int timeoutMs, CancellationToken ct)
    {
        var sw = Stopwatch.StartNew();
        using var timeoutCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        timeoutCts.CancelAfter(timeoutMs);

        string serviceName = KnownPorts.GetValueOrDefault(port, "Other");
        try
        {
            using var client = new TcpClient();
            await client.ConnectAsync(host, port, timeoutCts.Token);
            sw.Stop();
            return new PortScanItem { Port = port, Service = serviceName, State = "Открыт", LatencyMs = sw.ElapsedMilliseconds };
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested)
        {
            sw.Stop();
            return new PortScanItem { Port = port, Service = serviceName, State = "Фильтруется (таймаут)", LatencyMs = sw.ElapsedMilliseconds };
        }
        catch (SocketException)
        {
            sw.Stop();
            return new PortScanItem { Port = port, Service = serviceName, State = "Закрыт", LatencyMs = sw.ElapsedMilliseconds };
        }
    }
}
