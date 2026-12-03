using System.IO;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using SysAdminToolbox.Models;

namespace SysAdminToolbox.Services;

public sealed class SystemMetricsService
{
    private ulong _prevIdle;
    private ulong _prevKernel;
    private ulong _prevUser;
    private bool _hasCpuSample;

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
    private struct MemoryStatusEx
    {
        public uint dwLength;
        public uint dwMemoryLoad;
        public ulong ullTotalPhys;
        public ulong ullAvailPhys;
        public ulong ullTotalPageFile;
        public ulong ullAvailPageFile;
        public ulong ullTotalVirtual;
        public ulong ullAvailVirtual;
        public ulong ullAvailExtendedVirtual;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct FileTime
    {
        public uint LowDateTime;
        public uint HighDateTime;
        public ulong ToUInt64() => ((ulong)HighDateTime << 32) | LowDateTime;
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Auto, SetLastError = true)]
    private static extern bool GlobalMemoryStatusEx(ref MemoryStatusEx lpBuffer);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GetSystemTimes(out FileTime idleTime, out FileTime kernelTime, out FileTime userTime);

    public double SampleCpuPercent()
    {
        if (!GetSystemTimes(out var idleFt, out var kernelFt, out var userFt))
            return 0;

        ulong idle = idleFt.ToUInt64();
        ulong kernel = kernelFt.ToUInt64();
        ulong user = userFt.ToUInt64();

        if (!_hasCpuSample)
        {
            _prevIdle = idle;
            _prevKernel = kernel;
            _prevUser = user;
            _hasCpuSample = true;
            return 0;
        }

        ulong idleDiff = idle - _prevIdle;
        ulong kernelDiff = kernel - _prevKernel;
        ulong userDiff = user - _prevUser;

        _prevIdle = idle;
        _prevKernel = kernel;
        _prevUser = user;

        ulong total = kernelDiff + userDiff;
        if (total == 0)
            return 0;

        double usage = (double)(total - idleDiff) / total * 100.0;
        return Math.Round(Math.Clamp(usage, 0, 100), 1);
    }

    public (double TotalGb, double UsedGb, double Percent) GetMemoryInfo()
    {
        var mem = new MemoryStatusEx { dwLength = (uint)Marshal.SizeOf<MemoryStatusEx>() };
        if (!GlobalMemoryStatusEx(ref mem) || mem.ullTotalPhys == 0)
            return (0, 0, 0);

        double totalGb = mem.ullTotalPhys / (1024.0 * 1024 * 1024);
        double availGb = mem.ullAvailPhys / (1024.0 * 1024 * 1024);
        double usedGb = totalGb - availGb;
        double pct = usedGb / totalGb * 100.0;

        return (Math.Round(totalGb, 2), Math.Round(usedGb, 2), Math.Round(pct, 1));
    }

    public string GetUptimeFormatted()
    {
        var up = TimeSpan.FromMilliseconds(Environment.TickCount64);
        return $"{up.Days} дн. {up.Hours:D2}:{up.Minutes:D2}:{up.Seconds:D2}";
    }

    public List<DiskItem> GetDisks()
    {
        var result = new List<DiskItem>();
        foreach (var drive in DriveInfo.GetDrives())
        {
            if (!drive.IsReady || drive.TotalSize <= 0)
                continue;

            double totalGb = drive.TotalSize / (1024.0 * 1024 * 1024);
            double freeGb = drive.AvailableFreeSpace / (1024.0 * 1024 * 1024);
            double usedPct = (totalGb - freeGb) / totalGb * 100.0;

            result.Add(new DiskItem
            {
                Name = drive.Name,
                VolumeLabel = string.IsNullOrWhiteSpace(drive.VolumeLabel) ? "Локальный диск" : drive.VolumeLabel,
                Format = drive.DriveFormat,
                TotalGb = Math.Round(totalGb, 1),
                FreeGb = Math.Round(freeGb, 1),
                UsedPercent = Math.Round(usedPct, 1)
            });
        }
        return result;
    }

    public List<NetworkAdapterItem> GetNetworkAdapters()
    {
        var list = new List<NetworkAdapterItem>();
        foreach (var nic in NetworkInterface.GetAllNetworkInterfaces())
        {
            if (nic.NetworkInterfaceType == NetworkInterfaceType.Loopback)
                continue;

            var ipv4 = nic.GetIPProperties().UnicastAddresses
                .FirstOrDefault(a => a.Address.AddressFamily == AddressFamily.InterNetwork)?.Address.ToString() ?? "-";

            string mac = nic.GetPhysicalAddress().ToString();
            if (mac.Length == 12)
                mac = string.Join(":", Enumerable.Range(0, 6).Select(i => mac.Substring(i * 2, 2)));

            list.Add(new NetworkAdapterItem
            {
                Name = nic.Name,
                Type = nic.NetworkInterfaceType.ToString(),
                Status = nic.OperationalStatus.ToString(),
                IPv4 = ipv4,
                MacAddress = string.IsNullOrEmpty(mac) ? "-" : mac,
                SpeedMbps = nic.Speed > 0 ? $"{nic.Speed / 1_000_000} Мбит/с" : "-"
            });
        }
        return list.OrderByDescending(a => a.Status == "Up").ToList();
    }

    public SystemReportSnapshot BuildSnapshot(double cpuPercent)
    {
        var (totalGb, usedGb, ramPct) = GetMemoryInfo();
        return new SystemReportSnapshot
        {
            GeneratedAt = DateTime.Now,
            Uptime = GetUptimeFormatted(),
            CpuPercent = cpuPercent,
            RamTotalGb = totalGb,
            RamUsedGb = usedGb,
            RamPercent = ramPct,
            Disks = GetDisks(),
            Adapters = GetNetworkAdapters()
        };
    }
}
