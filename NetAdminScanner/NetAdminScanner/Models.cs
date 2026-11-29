using System.Text.Json.Serialization;

namespace NetAdminScanner;

/// <summary>
/// Результат DNS-резолвинга узла (имя, IPv4 и IPv6 адреса).
/// </summary>
public sealed class DnsResolutionResult
{
    public string Query { get; set; } = string.Empty;
    public bool Success { get; set; }
    public string? HostName { get; set; }
    public List<string> IPv4Addresses { get; set; } = [];
    public List<string> IPv6Addresses { get; set; } = [];
    public string? Error { get; set; }
}

/// <summary>
/// Результат одного ICMP Ping-запроса.
/// </summary>
public sealed class PingAttemptResult
{
    public int Sequence { get; set; }
    public bool Success { get; set; }
    public string Status { get; set; } = string.Empty;
    public long? RoundtripTimeMs { get; set; }
    public string? ReplyAddress { get; set; }
}

/// <summary>
/// Сводная статистика серии ICMP Ping-запросов.
/// </summary>
public sealed class PingSummaryResult
{
    public int Sent { get; set; }
    public int Received { get; set; }
    public double PacketLossPercent { get; set; }
    public long? MinRttMs { get; set; }
    public double? AvgRttMs { get; set; }
    public long? MaxRttMs { get; set; }
    public List<PingAttemptResult> Attempts { get; set; } = [];
}

/// <summary>
/// Результат проверки одного TCP-порта.
/// </summary>
public sealed class PortScanResult
{
    public int Port { get; set; }
    public string Service { get; set; } = "Unknown";
    public string Status { get; set; } = "Closed"; // Open, Closed, Filtered
    public long? LatencyMs { get; set; }
    public string? Detail { get; set; }
}

/// <summary>
/// Полный отчёт диагностики одного хоста (для вывода и экспорта в JSON).
/// </summary>
public sealed class HostDiagnosticReport
{
    public string Mode { get; set; } = "host-diagnostic";
    public DateTimeOffset TimestampUtc { get; set; } = DateTimeOffset.UtcNow;
    public string TargetHost { get; set; } = string.Empty;
    public int TimeoutMs { get; set; }
    public DnsResolutionResult Dns { get; set; } = new();
    public PingSummaryResult Ping { get; set; } = new();
    public List<PortScanResult> Ports { get; set; } = [];

    [JsonIgnore]
    public int OpenPortsCount => Ports.Count(p => p.Status == "Open");
}

/// <summary>
/// Активный узел, найденный при сканировании подсети (Ping-sweep).
/// </summary>
public sealed class SubnetHostResult
{
    public string IpAddress { get; set; } = string.Empty;
    public long RoundtripTimeMs { get; set; }
    public string? HostName { get; set; }
}

/// <summary>
/// Отчёт по сканированию подсети /24.
/// </summary>
public sealed class SubnetSweepReport
{
    public string Mode { get; set; } = "subnet-sweep";
    public DateTimeOffset TimestampUtc { get; set; } = DateTimeOffset.UtcNow;
    public string SubnetPrefix { get; set; } = string.Empty;
    public int ScannedHosts { get; set; } = 254;
    public int AliveCount => AliveHosts.Count;
    public List<SubnetHostResult> AliveHosts { get; set; } = [];
}
