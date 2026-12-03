namespace SysAdminToolbox.Models;

public sealed class DiskItem
{
    public string Name { get; set; } = string.Empty;
    public string VolumeLabel { get; set; } = string.Empty;
    public string Format { get; set; } = string.Empty;
    public double TotalGb { get; set; }
    public double FreeGb { get; set; }
    public double UsedPercent { get; set; }
    public string Status => UsedPercent >= 90 ? "Критично" : UsedPercent >= 80 ? "Внимание" : "OK";
}

public sealed class NetworkAdapterItem
{
    public string Name { get; set; } = string.Empty;
    public string Type { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public string IPv4 { get; set; } = "-";
    public string MacAddress { get; set; } = "-";
    public string SpeedMbps { get; set; } = "-";
}

public sealed class PortScanItem
{
    public int Port { get; set; }
    public string Service { get; set; } = "Unknown";
    public string State { get; set; } = "Закрыт";
    public long LatencyMs { get; set; }
}

public sealed class ServiceItem
{
    public string ServiceName { get; set; } = string.Empty;
    public string DisplayName { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public string StartType { get; set; } = string.Empty;
}

public sealed class IncidentRecord
{
    public int Id { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.Now;
    public string Workstation { get; set; } = string.Empty;
    public string UserName { get; set; } = string.Empty;
    public string Category { get; set; } = "Сеть";
    public string Priority { get; set; } = "Средний";
    public string Status { get; set; } = "Открыта";
    public string Description { get; set; } = string.Empty;
}

public sealed class SystemReportSnapshot
{
    public DateTime GeneratedAt { get; set; } = DateTime.Now;
    public string MachineName { get; set; } = Environment.MachineName;
    public string UserName { get; set; } = Environment.UserName;
    public string OsVersion { get; set; } = Environment.OSVersion.VersionString;
    public int LogicalProcessors { get; set; } = Environment.ProcessorCount;
    public string Uptime { get; set; } = string.Empty;
    public double CpuPercent { get; set; }
    public double RamTotalGb { get; set; }
    public double RamUsedGb { get; set; }
    public double RamPercent { get; set; }
    public List<DiskItem> Disks { get; set; } = [];
    public List<NetworkAdapterItem> Adapters { get; set; } = [];
}
