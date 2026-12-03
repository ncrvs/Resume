using System.IO;
using System.Text;
using System.Text.Json;
using SysAdminToolbox.Models;

namespace SysAdminToolbox.Services;

public sealed class IncidentStore
{
    private static readonly JsonSerializerOptions JsonOptions = new() { WriteIndented = true };
    private readonly string _storagePath;

    public IncidentStore()
    {
        string dir = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "SysAdminToolbox");
        Directory.CreateDirectory(dir);
        _storagePath = Path.Combine(dir, "incidents.json");
    }

    public List<IncidentRecord> Load()
    {
        if (!File.Exists(_storagePath))
        {
            var seed = new List<IncidentRecord>
            {
                new()
                {
                    Id = 1,
                    CreatedAt = DateTime.Now.AddHours(-3),
                    Workstation = "WS-ACC-04",
                    UserName = "Смирнова О.В.",
                    Category = "Сеть",
                    Priority = "Высокий",
                    Status = "Открыта",
                    Description = "Не подключается к корпоративному VPN после обновления Windows"
                },
                new()
                {
                    Id = 2,
                    CreatedAt = DateTime.Now.AddHours(-1),
                    Workstation = "WS-SALES-11",
                    UserName = "Козлов Д.А.",
                    Category = "Оборудование",
                    Priority = "Средний",
                    Status = "В работе",
                    Description = "Сетевой принтер HP LaserJet не печатает документы из 1С"
                }
            };
            Save(seed);
            return seed;
        }

        try
        {
            string json = File.ReadAllText(_storagePath, Encoding.UTF8);
            return JsonSerializer.Deserialize<List<IncidentRecord>>(json) ?? [];
        }
        catch
        {
            return [];
        }
    }

    public void Save(IEnumerable<IncidentRecord> records)
    {
        string json = JsonSerializer.Serialize(records, JsonOptions);
        File.WriteAllText(_storagePath, json, Encoding.UTF8);
    }

    public static void ExportCsv(IEnumerable<IncidentRecord> records, string filePath)
    {
        var sb = new StringBuilder();
        sb.AppendLine("Id;CreatedAt;Workstation;UserName;Category;Priority;Status;Description");
        foreach (var r in records)
        {
            string desc = r.Description.Replace(';', ',').Replace("\r", " ").Replace("\n", " ");
            sb.AppendLine($"{r.Id};{r.CreatedAt:yyyy-MM-dd HH:mm};{r.Workstation};{r.UserName};{r.Category};{r.Priority};{r.Status};{desc}");
        }
        File.WriteAllText(filePath, sb.ToString(), new UTF8Encoding(encoderShouldEmitUTF8Identifier: true));
    }
}
